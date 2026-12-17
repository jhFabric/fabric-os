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
