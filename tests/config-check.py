"""fabric-config check, renamed names and the keyboard default, in a private home."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
MOCK = """
    local stub = {}
    setmetatable(stub, { __index = function() return stub end, __call = function() end })
    local real = io.open
    io.open = function(path, ...)
      if path == "/etc/vconsole.conf" then path = os.getenv("VCONSOLE") end
      return real(path, ...)
    end
    hl = setmetatable({
      config = function(c)
        if c.input and c.input.kb_layout then print("LAYOUT", c.input.kb_layout, c.input.kb_variant) end
      end,
      bind = function(keys, _, opts)
        local mask, key = 0, keys:match("([^%s+]+)$")
        for name, bit in pairs({ SUPER = 64, CTRL = 4, ALT = 8, SHIFT = 1 }) do
          for part in keys:gmatch("[^%s+]+") do if part == name then mask = mask + bit end end
        end
        local line = keys .. "\\t" .. (opts and opts.description or "")
        print("BIND", line)
        return { modmask = mask, key = key, keycode = 0, submap = "",
                 unbind = function() print("UNBIND", line) end }
      end,
    }, { __index = stub })
"""


class Check(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.conf = self.root / ".config/fabric"
        (self.conf / "hypr").mkdir(parents=True)
        self.stubs = self.root / "stubs"
        self.stubs.mkdir()
        self.binds([])
        self.stub("notify-send", 'printf "%s\\n" "$@" >>"$HOME/notified"')
        self.stub("busctl", "exit 0")
        self.index = self.root / "index.json"
        subprocess.run(["make", "-s", "plugin-index", f"OUT={self.index}"], cwd=REPO, check=True)
        self.renames = self.root / "renames.json"
        self.rename()
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, LANG="C.UTF-8",
                        PATH=f"{self.stubs}:{REPO}/bin:/usr/bin", FABRIC_SH=str(REPO / "share/sh"),
                        FABRIC_PLUGIN_SYSTEM=str(REPO / "plugins"), FABRIC_PLUGIN_INDEX=str(self.index),
                        FABRIC_RENAMES=str(self.renames), VCONSOLE=str(self.root / "vconsole.conf"))

    def stub(self, name, body):
        f = self.stubs / name
        f.write_text("#!/bin/sh\n" + body + "\n")
        f.chmod(0o755)

    def binds(self, rows):
        (self.root / "binds.json").write_text(json.dumps(
            [dict(submap="", modmask=m, key=k, keycode=0, release=False, longPress=False, description=d)
             for m, k, d in rows]))
        self.stub("hyprctl", 'cat "$HOME/binds.json"')

    def rename(self, **kinds):
        self.renames.write_text(json.dumps({"bindings": {}, "menu": {}, "commands": {}} | kinds))

    def run_(self, *args, status=0):
        p = subprocess.run(args, env=self.env, cwd=REPO, capture_output=True, text=True, timeout=6)
        self.assertEqual(p.returncode, status, p.stdout + p.stderr)
        return p.stdout

    def check(self):
        out = self.run_("sh", "-c", "fabric-config check || [ $? = 1 ]").splitlines()
        return [] if out == ["Your configuration fits."] else out

    def put(self, name, value):
        (self.conf / name).write_text(value if isinstance(value, str) else json.dumps(value))

    def lua(self):
        return self.run_("lua", "-e", MOCK, "share/hypr/hyprland.lua").splitlines()

    def test_nothing_to_say(self):
        self.assertEqual(self.check(), [])
        self.put("bar.json", {"left": ["menu"], "right": {"add": ["weather"], "remove": ["keyboard"]}})
        self.put("menu.json", {"items": [{"id": "setup", "items": [{"id": "mine", "label": "Mine", "action": "true"}]}]})
        self.put("commands.json", {"commands": [{"id": "x", "name": "X", "command": "true"}]})
        self.assertEqual(self.check(), [])

    def test_names_that_are_not_there(self):
        self.put("bar.json", {"left": ["menu", "nowidget"], "right": {"add": [{"id": "weather", "after": "nobody"}],
                                                                       "remove": ["nothing"]}})
        self.put("menu.json", {"items": [{"id": "setup", "items": [{"id": "lost", "hidden": True}]}]})
        self.put("commands.json", {"commands": [{"id": "lost", "aliases": ["l"]}]})
        text = "\n".join(self.check())
        for part in ("no widget nowidget", "removes nothing", "after nobody", "setup.lost", "no command lost"):
            self.assertIn(part, text)

    def test_doubled_key(self):
        self.binds([(64, "B", "Browser"), (64, "b", "Mine"), (65, "B", "Other"), (0, "ESCAPE", "")])
        self.assertEqual(self.check(), ["META+B does several things at once: Browser, Mine"])

    def test_broken_files_and_copies(self):
        self.put("bar.json", "{")
        (self.conf / "themes/nord").mkdir(parents=True)
        (self.root / ".config/quickshell/fabric").mkdir(parents=True)
        text = "\n".join(self.check())
        for part in ("bar.json", "theme nord", "~/.config/quickshell/fabric"):
            self.assertIn(part, text)

    def test_notified_once(self):
        said = self.root / "notified"
        self.run_("fabric-config", "check", "--notify")
        self.assertFalse(said.exists())
        self.binds([(64, "B", "Browser"), (64, "B", "Mine")])
        self.run_("fabric-config", "check", "--notify")
        self.assertIn("META+B", said.read_text())
        said.unlink()
        self.run_("fabric-config", "check", "--notify")
        self.assertFalse(said.exists(), "a known finding is not repeated")

    def test_choices_of_the_key_editor(self):
        def row(combo, key, description):
            return f'{{combo="{combo}", description="{description}", submap="", mask=64, key="{key}", rebind=true}},'
        plain = [l.split("\t") for l in self.lua() if l.startswith("BIND")]
        _, combo, now = next(b for b in plain if b[1].startswith("SUPER + ") and b[1].count("+") == 1 and b[2]
                             and b[1].split()[-1].isalpha())
        key = combo.split()[-1]
        self.rename(bindings={"Old words": now})
        self.put("hypr/keybindings.lua", "return {" + row("SUPER + F11", key, "Old words")
                 + row("SUPER + F12", "X", "Never there") + "}")
        self.put("hypr/user.lua", 'error("private value")')
        out = self.lua()
        self.assertIn(f"UNBIND\t{combo}\t{now}", out)
        self.assertIn(f"BIND\tSUPER + F11\t{now}", out)
        text = "\n".join(self.check())
        self.assertIn("“Never there”", text)
        self.assertNotIn("Old words", text)
        self.assertIn("user.lua", text)
        self.assertNotIn("private value", text)

    def test_key_set_twice_by_the_user(self):
        self.put("hypr/keybindings.lua",
                 'return {{combo="SUPER + F12", description="Mine", submap="", mask=64, key="F9", rebind=true}}')
        self.put("hypr/user.lua", 'hl.bind("SUPER + F9", nil, { description = "Mine" })')
        self.lua()
        self.assertEqual(self.check(), ["META + F9 is set in your user.lua and in META+K, META+K wins"])
        # The editor marks it, and takes the marked row back.
        self.put("hypr/keybindings.lua", "-- " + json.dumps([dict(
            mask=64, key="F12", combo="SUPER + F12", keys="SUPER + F12", description="Mine", submap="", disabled=False,
            original=dict(mask=64, key="F9", combo="SUPER + F9", keys="SUPER + F9", description="Mine", submap=""))]) + "\nreturn {}")
        self.binds([(64, "F12", "Mine"), (64, "F1", "Other")])
        rows = json.loads(self.run_("fabric-keybindings", "list"))
        self.assertEqual([r.get("profile", False) for r in rows], [True, False])
        self.stub("hyprctl", """case $1 in
          reload) echo '[]' >"$HOME/binds.json"; echo ok ;;
          *) cat "$HOME/binds.json" ;; esac""")
        self.run_("fabric-keybindings", "disable", json.dumps(rows[0]))
        self.assertNotIn("profile", (self.conf / "hypr/keybindings.lua").read_text())

    def test_renamed_menu_rows_and_commands(self):
        self.rename(menu={"old": "setup", "old.deep": "toolbox.commands", "gone": None}, commands={"was": "now"})
        self.put("menu.json", {"items": [{"id": "old", "hidden": True, "items": [
            {"id": "deep", "icon": "x"}, {"id": "mine", "label": "Mine", "action": "true"}]}]})
        self.put("commands.json", {"commands": [{"id": "was", "hidden": True}]})
        before = (self.conf / "menu.json").read_bytes()
        read = lambda n: json.loads(self.run_("python3", "share/python/fabric_config.py", "read", n))
        rows = {i["id"]: i for i in read("menu")["items"]}
        self.assertEqual(set(rows), {"setup", "toolbox"})
        self.assertTrue(rows["setup"]["hidden"])
        self.assertEqual([i["id"] for i in rows["setup"]["items"]], ["mine"])
        self.assertEqual(rows["toolbox"]["items"][0]["icon"], "x")
        self.assertEqual(read("commands")["commands"], [{"id": "now", "hidden": True}])
        self.assertEqual((self.conf / "menu.json").read_bytes(), before)

    def test_keyboard_comes_from_the_machine(self):
        for text, want in [(None, "us\t"), ("KEYMAP=de\nXKBLAYOUT=de\n", "de\tdeadacute"),
                           ("XKBLAYOUT=de\nXKBVARIANT=nodeadkeys\n", "de\tnodeadkeys"),
                           ("XKBLAYOUT=fr\n", "fr\t"), ("KEYMAP=de-latin1\n", "de\tdeadacute"),
                           ("KEYMAP=us\n", "us\t"), ("KEYMAP=xx-odd\n", "us\t")]:
            f = self.root / "vconsole.conf"
            f.unlink(missing_ok=True)
            if text:
                f.write_text(text)
            self.assertIn("LAYOUT\t" + want, self.lua(), text)


if __name__ == "__main__":
    unittest.main()
