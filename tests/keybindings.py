"""Exercise the keybinding file and transitions without touching a session."""
import json
from pathlib import Path
import runpy
import shlex
import tempfile
import unittest

backend = runpy.run_path("bin/fabric-keybindings")
change, listing = backend["change"], backend["listing"]
default = dict(combo="SUPER + K", mask=64, key="K", description="Keybindings",
               keys="SUPER + K", submap="")


class Bindings(unittest.TestCase):
    def test_default(self):
        off = change("disable", default, [default], [])
        other = dict(default, submap="fabric-capture")
        self.assertEqual(listing([other], off), [other, off[0]])
        self.assertEqual(change("enable", off[0], [other], off), [])
        hidden = change("delete", off[0], [], off)
        self.assertEqual(listing([], hidden), [])
        self.assertEqual(hidden, change("delete", default, [default], []))

    def test_custom(self):
        row = dict(default, target="hello", command=True)
        with self.assertRaises(ValueError):
            change("add", row, [default], [])
        saved = change("add", row, [], [])
        active = listing([default], saved)[0]
        off = change("disable", active, [default], saved)
        with self.assertRaises(ValueError):
            change("enable", off[0], [default], off)
        self.assertEqual(change("enable", off[0], [], off), saved)
        self.assertEqual(change("delete", active, [default], saved), [])
        self.assertEqual(change("delete", off[0], [], off), [])

    def test_physical_conflict(self):
        row = dict(default, target="hello", command=True, physical="SUPER + code:45")
        with self.assertRaises(ValueError):
            change("add", row, [dict(default, combo=row["physical"])], [])

    def test_escape(self):
        for combo in ("Esc", "ESCAPE", "code:9", "SUPER + ESCAPE"):
            with self.assertRaisesRegex(ValueError, "reserved"):
                change("add", dict(combo=combo, target="echo example"), [], [])
            with self.assertRaisesRegex(ValueError, "reserved"):
                change("edit", dict(combo=combo, previous=default), [default], [])

    def test_remap(self):
        edit = dict(combo="SUPER + F10", keys="SUPER + F10", previous=default)
        moved = change("edit", edit, [default], [])
        self.assertEqual(moved[0]["original"], default)
        self.assertEqual(moved[0]["description"], default["description"])
        off = change("disable", moved[0], moved, moved)
        self.assertEqual(change("enable", off[0], [], off), moved)
        again = dict(combo="SUPER + F11", keys="SUPER + F11", previous=moved[0])
        twice = change("edit", again, moved, moved)
        self.assertEqual(twice[0]["original"], default)
        self.assertEqual(change("delete", twice[0], twice, twice),
                         change("delete", default, [default], []))

    def test_edit_target(self):
        edit = dict(combo=default["combo"], keys=default["keys"], previous=default,
                    target="hello", command=True, description="Hello")
        saved = change("edit", edit, [default], [])
        self.assertEqual(saved[0], dict(default, disabled=False))
        self.assertEqual(saved[1]["target"], "hello")
        replacement = dict(saved[1], previous=saved[1], target="echo edited", command=False)
        updated = change("edit", replacement, [saved[1]], saved)
        self.assertEqual(len(updated), 2)
        self.assertEqual(updated[1]["target"], "echo edited")
        self.assertEqual(change("delete", updated[1], [updated[1]], updated), [saved[0]])

    def test_edit_conflict(self):
        other = dict(default, combo="SUPER + F10", description="Other")
        with self.assertRaisesRegex(ValueError, "already in use"):
            change("edit", dict(combo=other["combo"], previous=default), [default, other], [])

    def test_file(self):
        with tempfile.TemporaryDirectory() as tmp:
            path = Path(tmp) / "keybindings.lua"
            backend["write"].__globals__["FILE"] = path
            target = """printf '%s' "München $HOME" """
            saved = [dict(default, target=target, command=False),
                     dict(default, target="test-id", command=True, combo="SUPER + R")]
            backend["write"](saved)
            self.assertEqual(backend["read"](), saved)
            lua = path.read_text().splitlines()[1:]
            self.assertIn(json.dumps(shlex.join(["bash", "-lc", target]), ensure_ascii=False), lua[1])
            self.assertIn("fabric-command run test-id", lua[2])


if __name__ == "__main__":
    unittest.main()
