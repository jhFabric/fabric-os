"""Offline regression tests for CLI, shell data and compositor layers."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest


class Config(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.env = dict(HOME=tmp.name, FABRIC_SH="share/sh",
                        FABRIC_PLUGIN_SYSTEM="plugins", PATH=f"{Path.cwd()}/bin:/usr/bin")
        self.conf = self.root / ".config/fabric"
        self.conf.mkdir(parents=True)
        self.helper = ["python3", "share/python/fabric_config.py"]

    def call(self, *args, ok=True, **kwargs):
        p = subprocess.run(args, env=self.env, capture_output=True, text=True, timeout=8, **kwargs)
        self.assertEqual(p.returncode == 0, ok, p.stderr)
        return p

    def registry(self):
        return json.loads(self.call("fabric-plugin", "list", "--json").stdout)

    def test_plugins(self):
        p = self.call("fabric-plugin", "list", "--json")
        self.assertFalse(p.stderr, p.stderr)
        self.assertEqual(len(json.loads(p.stdout)), len(list(Path("plugins").glob("*/plugin.json"))))
        self.assertTrue(all(p["enabled"] for p in self.registry().values()))
        file = self.conf / "plugins.json"
        for raw in ["", "{", "{}", "[]", '{"disabled":"oops"}', '{"disabled":[false]}',
                    '{"disabled":["weather"],"disabled":[]}']:
            file.write_text(raw)
            self.assertFalse(any(p["enabled"] for p in self.registry().values()))
            self.call("fabric-plugin", "enable", "weather", ok=False)
            self.assertEqual(file.read_text(), raw)
        file.write_text('{"disabled":["weather"]}')
        self.assertFalse(self.registry()["weather"]["enabled"])
        file.unlink()
        self.assertFalse(self.registry()["weather"]["enabled"])
        file.write_text('{"disabled":[]}')
        self.assertTrue(self.registry()["weather"]["enabled"])

    def test_plugin_writes(self):
        self.call("fabric-plugin", "disable", "streaming")
        file = self.conf / "plugins.json"
        self.assertIn("streaming", json.loads(file.read_text())["disabled"])
        self.assertNotIn("streaming/", (self.conf / "hypr/plugins.lua").read_text())
        self.call("fabric-plugin", "enable", "streaming")
        self.assertIn("streaming/", (self.conf / "hypr/plugins.lua").read_text())

    def test_feature(self):
        file = self.conf / "features.json"
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "tidal")
        file.write_text('{"streaming":"unknown"}')
        self.call("fabric-feature", "get", "streaming", ok=False)
        self.assertFalse(self.registry()["streaming"]["enabled"])
        self.call("plugins/streaming/bin/fabric-streaming", "name", ok=False)
        file.write_text('{"streaming":"spotify"}')
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "spotify")
        file.write_text('{"obsidian":"overlay"}')
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "spotify")
        file.write_text("")
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "spotify")
        self.call("fabric-feature", "set", "streaming", "tidal", ok=False)
        self.assertEqual(file.read_text(), "")

    def test_profile(self):
        target = self.root / "profile"
        target.write_text('{"disabled":["weather"]}')
        link = self.conf / "plugins.json"
        link.symlink_to(target)
        self.assertFalse(self.registry()["weather"]["enabled"])
        self.call("fabric-plugin", "enable", "weather", ok=False)
        self.assertTrue(link.is_symlink())
        target.unlink()
        self.assertFalse(self.registry()["weather"]["enabled"])
        self.env["XDG_CONFIG_HOME"] = str(self.root / "other")
        self.assertTrue(self.registry()["weather"]["enabled"])

    def test_command_edits(self):
        file = self.conf / "commands.json"
        file.write_text('{"commands":[{"id":"test","hidden":true}],"extra":true}')
        item = {"id":"test","name":"Test","command":"true"}
        self.call(*self.helper, "set", "commands", "test", input=json.dumps(item))
        self.assertEqual(json.loads(file.read_text()), {"commands":[item],"extra":True})
        self.assertEqual(file.stat().st_mode & 0o777, 0o600)
        self.call(*self.helper, "hide", "commands", "test")
        file.write_text("{")
        self.call(*self.helper, "remove", "commands", "test", ok=False)
        self.assertEqual(file.read_text(), "{")
        self.assertTrue(json.loads(self.call(*self.helper, "read", "commands").stdout)["commands"][0]["hidden"])

    def test_layers(self):
        for name, good, broken in [
            ("bar", {"center":["clock"]}, {"right":[None]}),
            ("commands", {"commands":[{"id":"test","hidden":True}]}, {"commands":[{"id":2}]}),
            ("menu", {"items":[{"id":"apps","hidden":True}]}, {"items":[{"id":"tools","items":{}}]})
        ]:
            f = self.conf / (name + ".json")
            f.write_text(json.dumps(good))
            self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), good)
            f.write_text(json.dumps(broken))
            self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), good)
            self.call(*self.helper, "strict", name, ok=False)
            self.assertEqual(json.loads(f.read_text()), broken)

    def test_lua_layers(self):
        d = self.conf / "hypr"
        d.mkdir()
        (d / "keyboard.lua").write_text("broken syntax")
        (d / "theme.lua").write_text('error("private runtime value")')
        (d / "cursor.lua").write_text('print("cursor applied")')
        (d / "plugins.lua").write_text('print("plugins applied")')
        (d / "scales.lua").write_text('return { TEST = 1.5 }')
        (d / "display-mode.lua").write_text('print("display applied")')
        personal = self.root / ".config/hypr"
        personal.mkdir()
        (personal / "user.lua").write_text('print("user applied"); error("private runtime value")')
        mock = """
            local stub = {}
            setmetatable(stub, { __index = function() return stub end, __call = function() end })
            hl = setmetatable({ monitor = function(r)
              if r.output == "TEST" then print("scale applied") end
            end }, { __index = stub })
        """
        for keys in ('error("private runtime value")', 'syntax error', 'return {false, 1}'):
            (d / "keybindings.lua").write_text(keys)
            p = self.call("lua", "-e", mock, "share/hypr/hyprland.lua")
            self.assertNotIn("private runtime value", p.stdout)
            self.assertIn("keyboard.lua", p.stdout)
            self.assertNotIn("numlock.lua", p.stdout)
            self.assertEqual([s for s in p.stdout.splitlines() if s.endswith("applied")],
                             [s+" applied" for s in ("cursor","plugins","user","display","scale")])

    def test_qml_loader(self):
        # A standalone Qt engine, with no Wayland, Quickshell or session bus.
        self.env.update(QT_QPA_PLATFORM="offscreen", XDG_RUNTIME_DIR=str(self.root))
        d = self.root / ".local/share/fabric/plugins/weather"
        d.mkdir(parents=True)
        (d / "plugin.json").write_text(json.dumps(dict(id="weather", name="Test", version="1.0.0",
            api=1, widgets={"broken":"Broken.qml", "valid":"Valid.qml"})))
        bad = d / "Broken.qml"
        bad.write_text("invalid syntax {")
        good = d / "Valid.qml"
        good.write_text("import QtQuick\nItem {}")
        widgets = self.registry()["weather"]["widgets"]
        self.assertEqual(widgets, {"broken":str(bad), "valid":str(good)})
        probe = d / "Probe.qml"
        probe.write_text("""
            import QtQuick
            Item {
                Loader { id: broken; sourceComponent: Qt.createComponent("Broken.qml") }
                Loader { id: valid; sourceComponent: Qt.createComponent("Valid.qml") }
                Timer {
                    running: true
                    interval: 10
                    onTriggered: {
                        if (!valid.item) Qt.exit(7)
                        else if (broken.item) Qt.exit(8)
                        else if (broken.sourceComponent.status === Component.Error) Qt.exit(9)
                        else Qt.exit(10)
                    }
                }
            }
        """)
        self.assertEqual(self.call("/usr/lib/qt6/bin/qml", str(probe), ok=False).returncode, 9)
        bad.write_text(good.read_text())
        self.assertEqual(self.call("/usr/lib/qt6/bin/qml", str(probe), ok=False).returncode, 8)

    def test_manifest(self):
        d = self.root / ".local/share/fabric/plugins/weather"
        d.mkdir(parents=True)
        file = d / "plugin.json"
        file.write_text("invalid")
        self.assertNotIn("weather", self.registry())
        data = dict(id="weather", name="Test", version="1.0.0", api=2)
        file.write_text(json.dumps(data))
        self.assertFalse(self.registry()["weather"]["enabled"])
        row = dict(id="ok", label="OK", action="true")
        cmd = dict(id="ok", name="OK", command="true")
        data.update(api=1, menu=dict(items=[None, {"id":"bad","label":[]}, row]),
                    overlays={"bad":"missing.qml"}, widgets=False,
                    commands=[1, {}, dict(cmd,aliases=[False]), cmd])
        file.write_text(json.dumps(data))
        p = self.call("fabric-plugin","list","--json")
        self.assertIn("weather", p.stderr)
        reg = json.loads(p.stdout)
        self.assertTrue(reg["commands"]["enabled"])
        self.assertEqual(reg["weather"]["menu"]["items"], [row])
        self.assertEqual(reg["weather"]["commands"], [cmd])
        self.assertEqual(reg["weather"]["overlays"], {})


if __name__ == "__main__":
    unittest.main()
