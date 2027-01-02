"""Offline regression tests for CLI, shell data and compositor layers."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class Config(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        index = self.root / "index.json"
        subprocess.run(["make", "-s", "plugin-index", f"OUT={index}"], check=True)
        self.env = dict(HOME=tmp.name, FABRIC_SH="share/sh", FABRIC_PLUGIN_INDEX=str(index),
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
        # Sound, but for another plugin API: the packaged one runs, and it says so.
        p = self.call("fabric-plugin", "list", "--json")
        self.assertFalse(json.loads(p.stdout)["weather"]["own"])
        self.assertIn("another plugin API", p.stderr)
        row = dict(id="ok", label="OK", action="true")
        cmd = dict(id="ok", name="OK", command="true")
        data.update(api=1, menu=dict(items=[None, {"id":"bad","label":[]}, row]),
                    overlays={"bad":"missing.qml"}, widgets=False,
                    commands=[1, {}, dict(cmd,aliases=[False]), cmd])
        file.write_text(json.dumps(data))
        p = self.call("fabric-plugin","list","--json")
        self.assertIn("weather", p.stderr)
        reg = json.loads(p.stdout)
        self.assertTrue(reg["calculator"]["enabled"])
        self.assertEqual(reg["weather"]["menu"]["items"], [row])
        self.assertEqual(reg["weather"]["commands"], [cmd])
        self.assertEqual(reg["weather"]["overlays"], {})

    # --- Configuration integrity across all five domains (phase 0, A1/R18) ---

    GOOD = {"features": {"streaming": "spotify"},
            "bar": {"center": ["clock"]},
            "menu": {"items": [{"id": "apps", "hidden": True}]},
            "commands": {"commands": [{"id": "test", "hidden": True}]}}

    def state_dir(self):
        # The one private state directory of this test's config home.
        base = self.root / ".local/state/fabric/config"
        entries = list(base.iterdir())
        self.assertEqual(len(entries), 1, entries)
        return entries[0]

    def test_fresh_state_all_domains(self):
        # No file and no history: every domain selects its shipped default.
        fresh = {"plugins": {"disabled": []}, "features": {}, "menu": {"items": []},
                 "commands": {"commands": []}, "bar": {}}
        for name, value in fresh.items():
            with self.subTest(domain=name):
                self.assertFalse((self.conf / (name + ".json")).exists())
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
        self.assertTrue(all(p["enabled"] for p in self.registry().values()))
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "tidal")

    def test_stored_empty_objects_without_valid_snapshot(self):
        # A stored {} is damage, not the fresh value returned for a missing file.
        for name in ("features", "bar"):
            with self.subTest(domain=name):
                f = self.conf / (name + ".json")
                f.write_text("{}")
                self.call(*self.helper, "read", name, ok=False)
                snapshot = self.state_dir() / (name + ".json")
                self.assertIsNone(json.loads(snapshot.read_text()), "a null snapshot records the broken first read")
                self.call(*self.helper, "strict", name, ok=False)
                self.assertEqual(f.read_text(), "{}", "the damaged original is kept")
                # The null snapshot is history: a later missing file is not first use.
                f.unlink()
                self.call(*self.helper, "read", name, ok=False)
                self.assertFalse(f.exists(), "a fallback read must not recreate the file")
                f.write_text("{}")
        reg = self.registry()
        self.assertFalse(reg["streaming"]["enabled"])
        self.assertFalse(reg["obsidian"]["enabled"])
        self.assertTrue(reg["weather"]["enabled"])

    def test_stored_empty_objects_with_valid_snapshot(self):
        for name in ("features", "bar"):
            value = self.GOOD[name]
            with self.subTest(domain=name):
                f = self.conf / (name + ".json")
                f.write_text(json.dumps(value))
                self.call(*self.helper, "read", name)
                f.write_text("{}")
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
                self.call(*self.helper, "strict", name, ok=False)
                self.assertEqual(f.read_text(), "{}", "the damaged original is kept")
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "spotify")
        self.assertTrue(self.registry()["streaming"]["enabled"])

    def test_stored_empty_objects_with_damaged_snapshot(self):
        for name in ("features", "bar"):
            with self.subTest(domain=name):
                f = self.conf / (name + ".json")
                f.write_text(json.dumps(self.GOOD[name]))
                self.call(*self.helper, "read", name)
                snapshot = self.state_dir() / (name + ".json")
                snapshot.write_text("{")
                f.write_text("{}")
                self.call(*self.helper, "read", name, ok=False)
                self.call(*self.helper, "strict", name, ok=False)
                self.assertEqual(f.read_text(), "{}")
                self.assertEqual(snapshot.read_text(), "{", "the damaged snapshot is kept")

    def test_missing_after_valid_all_domains(self):
        # Once observed, a missing file keeps serving its last valid state.
        for name, value in self.GOOD.items():
            with self.subTest(domain=name):
                f = self.conf / (name + ".json")
                f.write_text(json.dumps(value))
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
                f.unlink()
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
                self.call(*self.helper, "strict", name, ok=False)
                self.assertFalse(f.exists(), "a fallback read must not recreate the file")
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "spotify")

    def test_empty_and_truncated_all_domains(self):
        for name, value in self.GOOD.items():
            f = self.conf / (name + ".json")
            f.write_text(json.dumps(value))
            self.call(*self.helper, "read", name)
            for raw in ("", "{"):
                with self.subTest(domain=name, raw=raw):
                    f.write_text(raw)
                    self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
                    self.call(*self.helper, "strict", name, ok=False)
                    self.assertEqual(f.read_text(), raw, "the damaged original is kept")

    def test_duplicate_keys_all_domains(self):
        duplicate = {"features": '{"streaming":"spotify","streaming":"tidal"}',
                     "bar": '{"center":["clock"],"center":[]}',
                     "menu": '{"items":[],"items":[]}',
                     "commands": '{"commands":[],"commands":[]}'}
        for name, value in self.GOOD.items():
            f = self.conf / (name + ".json")
            f.write_text(json.dumps(value))
            self.call(*self.helper, "read", name)
            with self.subTest(domain=name):
                f.write_text(duplicate[name])
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
                self.call(*self.helper, "strict", name, ok=False)
                self.assertEqual(f.read_text(), duplicate[name])

    def test_damaged_snapshot_and_repair(self):
        # No usable last-good state: nothing is activated, nothing is overwritten.
        f = self.conf / "plugins.json"
        f.write_text('{"disabled":["weather"]}')
        self.assertFalse(self.registry()["weather"]["enabled"])
        snapshot = self.state_dir() / "plugins.json"
        self.assertTrue(snapshot.is_file())
        f.write_text("{")
        snapshot.write_text("{")
        p = self.call("fabric-plugin", "list", "--json")
        self.assertFalse(any(plugin["enabled"] for plugin in json.loads(p.stdout).values()))
        self.call("fabric-plugin", "enable", "weather", ok=False)
        self.assertEqual(f.read_text(), "{", "the damaged original is kept")
        self.assertEqual(snapshot.read_text(), "{", "the damaged snapshot is kept")
        # Repair: a valid file is read again, refreshes the snapshot, writes work again.
        f.write_text('{"disabled":["weather"]}')
        self.assertFalse(self.registry()["weather"]["enabled"])
        self.assertEqual(json.loads(snapshot.read_text()), {"disabled": ["weather"]})
        self.call("fabric-plugin", "enable", "weather")
        self.assertTrue(self.registry()["weather"]["enabled"])
        self.call("fabric-plugin", "disable", "weather")
        self.assertFalse(self.registry()["weather"]["enabled"])

    def test_broken_first_read_then_repair(self):
        # A broken first read records a null snapshot; a later repair counts.
        f = self.conf / "bar.json"
        f.write_text("{")
        self.call(*self.helper, "read", "bar", ok=False)
        snapshot = self.state_dir() / "bar.json"
        self.assertIsNone(json.loads(snapshot.read_text()), "a null snapshot records the broken first read")
        self.call(*self.helper, "strict", "bar", ok=False)
        self.assertEqual(f.read_text(), "{")
        good = {"right": ["tray"]}
        f.write_text(json.dumps(good))
        self.assertEqual(json.loads(self.call(*self.helper, "read", "bar").stdout), good)
        self.assertEqual(json.loads(snapshot.read_text()), good)
        # Damaged again after the repair: the repaired state is the fallback.
        f.write_text("")
        self.assertEqual(json.loads(self.call(*self.helper, "read", "bar").stdout), good)
        self.assertEqual(f.read_text(), "")

    def test_independent_domains(self):
        for name, value in self.GOOD.items():
            (self.conf / (name + ".json")).write_text(json.dumps(value))
            self.call(*self.helper, "read", name)
        # A damaged plugins.json changes nothing in the other domains.
        (self.conf / "plugins.json").write_text("{")
        self.assertFalse(any(p["enabled"] for p in self.registry().values()))
        for name, value in self.GOOD.items():
            with self.subTest(domain=name):
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
        self.assertEqual(self.call("fabric-feature", "get", "streaming").stdout.strip(), "spotify")
        # A damaged features.json disables only the plugins that declare settings.
        (self.conf / "plugins.json").write_text('{"disabled":[]}')
        (self.state_dir() / "features.json").unlink()
        (self.conf / "features.json").write_text("{")
        reg = self.registry()
        self.assertFalse(reg["streaming"]["enabled"])
        self.assertFalse(reg["obsidian"]["enabled"])
        self.assertTrue(reg["weather"]["enabled"])
        self.assertEqual(json.loads(self.call(*self.helper, "read", "bar").stdout),
                         self.GOOD["bar"])

    def test_explicit_empty_menu_and_commands(self):
        # A syntactically valid empty configuration is an explicit choice.
        for name, value in (("menu", {"items": []}), ("commands", {"commands": []})):
            with self.subTest(domain=name):
                f = self.conf / (name + ".json")
                f.write_text(json.dumps(value))
                self.assertEqual(json.loads(self.call(*self.helper, "read", name).stdout), value)
                self.assertEqual(json.loads(self.call(*self.helper, "strict", name).stdout), value)
                self.assertEqual(json.loads(f.read_text()), value)

    # --- Plugin isolation beside working neighbours (phase 0, A2/R19) ---

    def test_bad_plugin_neighbour_unaffected(self):
        own = self.root / ".local/share/fabric/plugins"
        broken = own / "broken"
        broken.mkdir(parents=True)
        (broken / "plugin.json").write_text("{")   # no executable fallback
        good = own / "good"
        good.mkdir(parents=True)
        row = {"id": "ok", "label": "OK", "action": "true"}
        cmd = {"id": "ok", "name": "OK", "command": "true"}
        (good / "plugin.json").write_text(json.dumps(dict(id="good", name="Good", version="1.0.0",
            api=1, menu={"items": [row]}, commands=[cmd])))
        p = self.call("fabric-plugin", "list", "--json")
        self.assertIn("broken", p.stderr, "the diagnosis names the plugin")
        reg = json.loads(p.stdout)
        self.assertNotIn("broken", reg)
        self.assertTrue(reg["good"]["enabled"])
        self.assertEqual(reg["good"]["menu"]["items"], [row])
        self.assertEqual(reg["good"]["commands"], [cmd])

    def test_qml_loader_neighbour(self):
        # A broken widget component does not take down a neighbouring plugin.
        self.env.update(QT_QPA_PLATFORM="offscreen", XDG_RUNTIME_DIR=str(self.root))
        own = self.root / ".local/share/fabric/plugins"
        for plugin, widgets in (("weather", {"broken": "Broken.qml", "valid": "Valid.qml"}),
                                ("neighbour", {"fine": "Fine.qml"})):
            d = own / plugin
            d.mkdir(parents=True)
            (d / "plugin.json").write_text(json.dumps(dict(id=plugin, name=plugin, version="1.0.0",
                api=1, widgets=widgets)))
            for widget, qml in widgets.items():
                (d / qml).write_text("invalid syntax {" if widget == "broken"
                                     else "import QtQuick\nItem {}")
        reg = self.registry()
        self.assertEqual(reg["weather"]["widgets"]["valid"], str(own / "weather/Valid.qml"))
        self.assertEqual(reg["neighbour"]["widgets"]["fine"], str(own / "neighbour/Fine.qml"))
        probe = self.root / "Probe.qml"
        probe.write_text("""
            import QtQuick
            Item {
                Loader { id: broken; sourceComponent: Qt.createComponent("file://%s") }
                Loader { id: valid; sourceComponent: Qt.createComponent("file://%s") }
                Loader { id: neighbour; sourceComponent: Qt.createComponent("file://%s") }
                Timer {
                    running: true
                    interval: 300
                    onTriggered: {
                        if (!valid.item) Qt.exit(7)
                        else if (!neighbour.item) Qt.exit(6)
                        else if (broken.item) Qt.exit(8)
                        else if (!broken.sourceComponent) Qt.exit(20)
                        else if (broken.sourceComponent.status === Component.Error) {
                            // The naked qml runner swallows console.log, so the
                            // exit code carries whether Qt's diagnosis names the
                            // broken component's own file: 9 yes, 11 no.
                            const e = broken.sourceComponent.errorString()
                            Qt.exit(e.indexOf("Broken.qml") >= 0 ? 9 : 11)
                        }
                        else Qt.exit(10)
                    }
                }
            }
        """ % (own / "weather/Broken.qml", own / "weather/Valid.qml", own / "neighbour/Fine.qml"))
        p = self.call("/usr/lib/qt6/bin/qml", str(probe), ok=False)
        self.assertEqual(p.returncode, 9, p.stdout + p.stderr)

    # --- Lua layer and generated plugin-load isolation (phase 0, A3/R20) ---

    LUA_MOCK = """
        local stub = {}
        setmetatable(stub, { __index = function() return stub end, __call = function() end })
        hl = setmetatable({ monitor = function(r)
          if r.output == "TEST" then print("scale applied") end
        end }, { __index = stub })
    """

    def lua_layers(self):
        d = self.conf / "hypr"
        d.mkdir(exist_ok=True)
        (d / "display-mode.lua").write_text('print("display applied")')
        (d / "scales.lua").write_text('return { TEST = 1.5 }')
        personal = self.root / ".config/hypr"
        personal.mkdir(exist_ok=True)
        (personal / "user.lua").write_text('print("user applied")')
        return self.call("lua", "-e", self.LUA_MOCK, "share/hypr/hyprland.lua")

    def test_user_file_new_place_first(self):
        self.assertIn("user applied", self.lua_layers().stdout)          # only the old place
        (self.conf / "hypr/user.lua").write_text('print("new place applied")')
        out = self.lua_layers().stdout
        self.assertIn("new place applied", out)
        self.assertNotIn("user applied", out)

    def test_one_session_command(self):
        wanted = "/usr/lib/fabric/fabric-session"
        for f in ("share/wayland-sessions/fabric.desktop", "share/greetd/config.toml",
                  "libexec/fabric-greeter", "shell/greeter.qml"):
            text = Path(f).read_text()
            self.assertIn(wanted, text, f)
            self.assertNotIn("hyprland.desktop", text, f)
        fake = self.root / "bin"
        fake.mkdir(exist_ok=True)
        (fake / "uwsm").write_text('#!/bin/sh\nprintf "%s\\n" "$@"\n')
        (fake / "busctl").write_text(f'#!/bin/sh\necho "$@" >>{self.root}/busctl\nexit 1\n')
        (fake / "systemctl").write_text('#!/bin/sh\necho "$SPLASH"\n')
        for f in fake.iterdir():
            f.chmod(0o755)
        env = {"PATH": f"{fake}:/usr/bin", "XDG_RUNTIME_DIR": str(self.root)}
        # GDM's own sign-in ends the boot splash only for a session that runs.
        p = subprocess.run(["libexec/fabric-session"], text=True, capture_output=True, env=env | {"SPLASH": "activating"})
        self.assertEqual(p.stdout.split()[:4], ["start", "-g", "-1", "-e"])
        self.assertIn("RegisterSession", (self.root / "busctl").read_text())
        p = subprocess.run(["libexec/fabric-session"], text=True, capture_output=True, env=env | {"SPLASH": "active"})
        self.assertEqual(p.stdout.split(), ["start", "-e", "-D", "Fabric:Hyprland", "-N", "Fabric", "--",
                         "start-hyprland", "--", "--config", f"{self.root}/fabric-hyprland.lua"])
        self.assertEqual((self.root / "fabric-hyprland.lua").read_text(),
                         'dofile("/usr/share/fabric/hypr/hyprland.lua")\n')
        for f in Path("system/systemd-user").iterdir():
            self.assertNotIn("WantedBy=graphical-session.target", f.read_text(), f)

    def test_no_desktop_while_a_lock_is_taken_over(self):
        # Hyprland draws the desktop for lockdead_screen_delay after every lock
        # request that has no picture yet, also over an existing lock.
        mock = self.LUA_MOCK + """
            misc = {}
            rawset(hl, "config", function(c) for k, v in pairs(c.misc or {}) do misc[k] = v end end)
        """
        show = """
            dofile("share/hypr/hyprland.lua")
            for _, k in ipairs({"allow_session_lock_restore", "lockdead_screen_delay", "session_lock_xray"}) do
              print("misc", k, misc[k])
            end
        """
        p = self.call("lua", "-e", mock, "-e", show)
        self.assertEqual([s.split()[1:] for s in p.stdout.splitlines() if s.startswith("misc\t")],
                         [["allow_session_lock_restore", "true"], ["lockdead_screen_delay", "0"],
                          ["session_lock_xray", "nil"]])

    def test_monitor_and_close_all_keys(self):
        # META+CTRL+arrow does nothing without a monitor that way, and
        # META+SHIFT+Q ignores the call Hyprland adds after the release.
        mock = self.LUA_MOCK + """
            binds, dispatched, on = {}, {}, {}
            local function set(k, v) rawset(hl, k, v) end
            set("on", function(name, f) on[name] = f end)
            set("bind", function(keys, action) binds[keys] = action end)
            set("dispatch", function(what) dispatched[#dispatched + 1] = what end)
            set("get_monitors", function() return {} end)
            set("get_monitor", function(d) return d == "r" and { name = "RIGHT" } or nil end)
            set("get_windows", function() return { { address = "1" }, { address = "2" } } end)
            set("dsp", setmetatable({ focus = function(t) return "focus " .. (t.monitor or "workspace") end,
              window = setmetatable({ close = function(t) return "close " .. t.window end },
                                    { __index = stub }) }, { __index = stub }))
        """
        show = """
            dofile("share/hypr/hyprland.lua")
            local function run(keys)
              dispatched = {}
              binds[keys]()
              print("run", keys, table.concat(dispatched, ","))
            end
            run("SUPER + CTRL + left")
            run("SUPER + CTRL + right")
            on["input.keyboard.key"](nil, nil, 1)
            run("SUPER + SHIFT + Q")
            on["input.keyboard.key"](nil, nil, 0)
            run("SUPER + SHIFT + Q")
            print("run", "old", tostring(binds["SUPER + SHIFT + DELETE"]))
        """
        p = self.call("lua", "-e", mock, "-e", show)
        self.assertEqual([s.split("\t")[1:] for s in p.stdout.splitlines() if s.startswith("run\t")],
                         [["SUPER + CTRL + left", ""], ["SUPER + CTRL + right", "focus RIGHT"],
                          ["SUPER + SHIFT + Q", "close address:1,close address:2,focus workspace"],
                          ["SUPER + SHIFT + Q", ""], ["old", "nil"]])

    def test_dictation_keys(self):
        # Both keys talk while held, whichever key is let go first, and over a
        # reload of the configuration. A typed D does nothing.
        script = """
            fabric = { mainMod = "SUPER" }
            local content
            io.open = function(p, mode)
              if p == "/usr/bin/voxtype" then return { close = function() end } end
              if mode ~= "w" and not content then return nil end
              return { read = function() return content end, write = function(_, t) content = t end, close = function() end }
            end
            os.remove = function() content = nil end
            local press, event, sent = {}, nil, {}
            hl = { dsp = { exec_cmd = function(c) return c end },
                   on = function(name, f) assert(name == "input.keyboard.key"); event = f end,
                   dispatch = function(c) sent[#sent + 1] = c end,
                   bind = function(keys, f) press[keys] = f end }
            local function load() dofile("plugins/dictation/hypr.lua") end
            local function down(keys) event(133, 5, 1); event(40, 6, 1); if keys then press[keys]() end end
            local META, D = 133, 40
            local function up(...) for _, c in ipairs({ ... }) do event(c, 7, 0) end end
            load()
            event(D, 5, 1); up(D)
            down("SUPER + D"); up(D, META)
            down("SUPER + SHIFT + D"); up(META, D)
            down("SUPER + D"); load(); up(META, D); up(D)
            down("SUPER + D"); down("SUPER + D"); up(D, META)   -- the first letting go was lost
            down("SUPER + D"); event(D, 0, 1); event(D, 0, 0); event(50, 0, 1)   -- wtype types meanwhile
            sent[#sent + 1] = "typed"; up(D, META)
            print(table.concat(sent, ","))
        """
        start, stop = "voxtype record start", "voxtype record stop"
        self.assertEqual(self.call("lua", "-e", script).stdout.strip(), ",".join([start, stop] * 3 + [start, start, stop, start, "typed", stop]))

    def test_lua_plugins_file_broken(self):
        # A broken generated plugins.lua does not stop the later layers.
        d = self.conf / "hypr"
        d.mkdir()
        (d / "plugins.lua").write_text("syntax error")
        p = self.lua_layers()
        self.assertIn("plugins.lua", p.stdout)
        applied = [s for s in p.stdout.splitlines() if s.endswith("applied")]
        self.assertEqual(applied, ["user applied", "display applied", "scale applied"])

    def test_lua_plugin_modules_isolated(self):
        # The generated plugins.lua protects each plugin module on its own:
        # a throwing module neither leaks its payload nor stops the next one.
        system = self.root / "sysplugins"
        for name, body in (("broken", 'error("private runtime value")'),
                           ("good", 'print("good applied")')):
            d = system / name
            d.mkdir(parents=True)
            (d / "plugin.json").write_text(json.dumps(dict(id=name, name=name, version="1.0.0",
                                                           api=1, hypr="keys.lua")))
            (d / "keys.lua").write_text(body)
        index = self.root / "sysplugins-index.json"
        subprocess.run(["make", "-s", "plugin-index", f"OUT={index}", f"PLUGINS={system}"],
                       check=True)
        env = dict(self.env, FABRIC_PLUGIN_SYSTEM=str(system), FABRIC_PLUGIN_INDEX=str(index))
        p = subprocess.run(["fabric-plugin", "hypr"], env=env, capture_output=True, text=True, timeout=8)
        self.assertEqual(p.returncode, 0, p.stderr)
        generated = (self.conf / "hypr/plugins.lua").read_text()
        self.assertIn("broken", generated)
        self.assertIn("good", generated)
        d = self.conf / "hypr"
        (d / "display-mode.lua").write_text('print("display applied")')
        (d / "scales.lua").write_text('return { TEST = 1.5 }')
        personal = self.root / ".config/hypr"
        personal.mkdir()
        (personal / "user.lua").write_text('print("user applied")')
        p = subprocess.run(["lua", "-e", self.LUA_MOCK, "share/hypr/hyprland.lua"],
                           env=env, capture_output=True, text=True, timeout=8)
        self.assertEqual(p.returncode, 0, p.stderr)
        self.assertNotIn("private runtime value", p.stdout + p.stderr)
        self.assertRegex(p.stdout, r"fabric plugin .*broken.*: load failed")
        applied = [s for s in p.stdout.splitlines() if s.endswith("applied")]
        self.assertEqual(applied, ["good applied", "user applied", "display applied", "scale applied"])


class PluginRenameRegression(unittest.TestCase):
    """Exercise the claude-to-agents rename through real offline interfaces."""

    repo = Path(__file__).resolve().parents[1]

    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.home = self.root / "home"
        self.xdg_config = self.root / "config"
        self.xdg_data = self.root / "data"
        self.xdg_state = self.root / "state"
        self.conf = self.xdg_config / "fabric"
        self.system = self.root / "system"
        self.own = self.xdg_data / "fabric/plugins"
        for directory in (self.home, self.conf, self.system, self.own, self.xdg_state):
            directory.mkdir(parents=True, exist_ok=True)
        stubs = self.root / "stubs"
        stubs.mkdir()
        for name in ("pacman", "sudo", "hyprctl"):
            path = stubs / name
            path.write_text("#!/bin/sh\nexit 99\n")
            path.chmod(0o755)
        self.delivery = self.root / "delivery-stub"
        self.delivery.write_text("#!/bin/sh\nexit 99\n")
        self.delivery.chmod(0o755)
        self.index = self.root / "index.json"
        self.catalogue = self.root / "catalogue"
        self.publish(agents=["claude"], independent=[])
        self.env = dict(
            HOME=str(self.home),
            XDG_CONFIG_HOME=str(self.xdg_config),
            XDG_DATA_HOME=str(self.xdg_data),
            XDG_STATE_HOME=str(self.xdg_state),
            FABRIC_SH=str(self.repo / "share/sh"),
            FABRIC_PLUGIN_SYSTEM=str(self.system),
            FABRIC_PLUGIN_INDEX=str(self.index),
            FABRIC_DELIVERY=str(self.delivery),
            PATH=f"{stubs}:{self.repo}/bin:/usr/bin",
        )
        self.helper = ["python3", str(self.repo / "share/python/fabric_config.py")]

    def call(self, *args, ok=True, env=None, **kwargs):
        p = subprocess.run(args, cwd=self.repo, env=self.env if env is None else env,
                           capture_output=True, text=True, timeout=8, **kwargs)
        self.assertEqual(p.returncode == 0, ok,
                         f"{args}: stdout={p.stdout!r}, stderr={p.stderr!r}")
        return p

    def registry(self, env=None):
        p = self.call("fabric-plugin", "list", "--json", env=env)
        self.assertFalse(p.stderr, p.stderr)
        return json.loads(p.stdout)

    def other_env(self):
        other = self.root / "other"
        for directory in (other / "home", other / "config/fabric",
                          other / "data", other / "state"):
            directory.mkdir(parents=True, exist_ok=True)
        env = dict(self.env)
        env.update(HOME=str(other / "home"), XDG_CONFIG_HOME=str(other / "config"),
                   XDG_DATA_HOME=str(other / "data"), XDG_STATE_HOME=str(other / "state"))
        return env

    def publish(self, **plugins):
        """Generate the index from {id: former ids} with the packaged rule."""
        shutil.rmtree(self.catalogue, ignore_errors=True)
        for name, former in plugins.items():
            (self.catalogue / name).mkdir(parents=True)
            (self.catalogue / name / "plugin.json").write_text(json.dumps(dict(
                id=name, name=name, version="1.0.0", api=1, tier="core", fromCore=True,
                **(dict(renamedFrom=former) if former else {}))))
        subprocess.run(["make", "-s", "plugin-index", f"OUT={self.index}", f"PLUGINS={self.catalogue}"],
                       cwd=self.repo, check=True)

    def choices(self):
        return json.loads((self.conf / "plugins.json").read_text())

    def bindings(self):
        self.call("fabric-plugin", "hypr")
        return (self.conf / "hypr/plugins.lua").read_text()

    def files(self, directory):
        return {p.relative_to(directory): p.read_bytes() for p in directory.rglob("*") if p.is_file()}

    def make_plugin(self, plugin_id, root=None, widget=None, version="1.0.0", hypr=False, **extra):
        root = self.system if root is None else root
        widget = widget or plugin_id
        qml = widget[:1].upper() + widget[1:] + ".qml"
        directory = root / plugin_id
        directory.mkdir(parents=True, exist_ok=True)
        manifest = dict(id=plugin_id,
                        name="Agents" if plugin_id in ("claude", "agents") else plugin_id,
                        version=version, api=1, tier="core", fromCore=True,
                        widgets={widget: qml}, **extra)
        if hypr:
            manifest["hypr"] = "keys.lua"
            (directory / "keys.lua").write_text("-- synthetic fixture\n")
        (directory / "plugin.json").write_text(json.dumps(manifest))
        (directory / qml).write_text("import QtQuick\nItem {}\n")
        return directory

    def write_choices(self, disabled, env=None):
        config = Path((env or self.env)["XDG_CONFIG_HOME"]) / "fabric"
        config.mkdir(parents=True, exist_ok=True)
        (config / "plugins.json").write_text(json.dumps({"disabled": disabled}))

    def read_bar(self):
        return json.loads(self.call(*self.helper, "read", "bar").stdout)

    @staticmethod
    def entry_ids(entries):
        return [entry if isinstance(entry, str) else entry.get("id", "") for entry in entries]

    def test_t01_old_disabled_id_does_not_activate_renamed_plugin(self):
        self.make_plugin("agents", version="0.5.0")
        self.write_choices(["claude"])
        registry = self.registry()
        self.assertIn("agents", registry, "the updated plugin must be present in the registry")
        self.assertNotIn("claude", registry, "the fixture models the completed package rename")
        self.assertFalse(registry["agents"]["enabled"],
                         "disabled claude must not become enabled agents after the rename")

    def test_t02_old_active_id_keeps_the_function_available(self):
        self.publish(claude=[])
        old = self.make_plugin("claude", version="0.4.0")
        self.assertTrue(self.registry()["claude"]["enabled"])
        old.rename(self.root / "retired-claude")
        self.publish(agents=["claude"])
        self.make_plugin("agents", version="0.5.0")
        registry = self.registry()
        self.assertTrue(registry["agents"]["enabled"])
        self.call("fabric-plugin", "on", "agents")
        self.assertTrue(Path(registry["agents"]["widgets"]["agents"]).is_file())

    def test_t03_new_id_explicit_disable_and_enable_remain_effective(self):
        self.make_plugin("agents")
        self.write_choices(["agents"])
        self.assertFalse(self.registry()["agents"]["enabled"])
        self.call("fabric-plugin", "enable", "agents")
        self.assertTrue(self.registry()["agents"]["enabled"])
        self.assertEqual(json.loads((self.conf / "plugins.json").read_text()), {"disabled": []})
        self.call("fabric-plugin", "disable", "agents")
        self.assertFalse(self.registry()["agents"]["enabled"])

    def test_t04_mixed_disabled_ids_are_idempotent(self):
        self.make_plugin("agents")
        self.write_choices(["claude", "agents"])
        before = (self.conf / "plugins.json").read_bytes()
        first = self.registry()
        second = self.registry()
        self.assertFalse(first["agents"]["enabled"])
        self.assertFalse(second["agents"]["enabled"])
        self.assertEqual(first, second)
        self.assertEqual((self.conf / "plugins.json").read_bytes(), before)

    def test_t05_new_personal_fork_keeps_priority_and_contents(self):
        self.make_plugin("agents", hypr=True)
        self.call("fabric-plugin", "fork", "agents")
        fork = self.own / "agents"
        (fork / "keys.lua").write_text("-- personal fork marker\n")
        before = {p.relative_to(fork): p.read_bytes() for p in fork.rglob("*") if p.is_file()}
        self.make_plugin("agents", version="0.6.0", hypr=True)
        self.call("fabric-plugin", "hypr")
        after = {p.relative_to(fork): p.read_bytes() for p in fork.rglob("*") if p.is_file()}
        self.assertEqual(after, before)
        registry = self.registry()
        self.assertTrue(registry["agents"]["own"])
        self.assertTrue(registry["agents"]["enabled"])
        self.assertEqual(registry["agents"]["dir"], str(fork))
        bindings = (self.conf / "hypr/plugins.lua").read_text()
        self.assertIn(str(fork / "keys.lua"), bindings)
        self.assertNotIn(str(self.system / "agents/keys.lua"), bindings)

    def test_t07_old_bar_layout_preserves_independent_entries(self):
        self.publish(claude=[])
        old = self.make_plugin("claude", version="0.4.0")
        original = {"left": ["claude", {"id": "clock", "calendar": "~/bin/cal"}, "weather"],
                    "right": ["tray"], "indicators": {"lidAwake": "~/bin/lid"}}
        (self.conf / "bar.json").write_text(json.dumps(original))
        old_registry = self.registry()
        self.assertTrue(Path(old_registry["claude"]["widgets"]["claude"]).is_file())
        old.rename(self.root / "retired-claude")
        self.publish(agents=["claude"])
        self.make_plugin("agents", version="0.5.0")
        registry = self.registry()
        self.assertTrue(registry["agents"]["enabled"])
        self.assertTrue(Path(registry["agents"]["widgets"]["agents"]).is_file())
        layout = self.read_bar()
        def independent(entries):
            return [entry for entry in entries
                    if self.entry_ids([entry])[0] not in ("claude", "agents")]
        self.assertEqual(independent(layout["left"]), independent(original["left"]))
        self.assertEqual(layout["right"], original["right"])
        self.assertEqual(layout["indicators"], original["indicators"])
        self.assertEqual(layout, original)
        # tests/bar.py resolves these references with the shell's own QML.

    def test_t07_existing_new_bar_reference_keeps_settings(self):
        self.make_plugin("agents")
        original = {"left": [{"id": "agents", "custom": "keep"}, "clock"],
                    "center": ["weather"], "right": ["tray"]}
        (self.conf / "bar.json").write_text(json.dumps(original))
        registry = self.registry()
        layout = self.read_bar()
        self.assertEqual(layout, original)
        self.assertEqual(self.entry_ids(layout["left"]).count("agents"), 1)
        self.assertEqual(layout["left"][0]["custom"], "keep")
        self.assertTrue(Path(registry["agents"]["widgets"]["agents"]).is_file())

    def test_t07_intentionally_absent_bar_reference_is_not_reinserted(self):
        self.make_plugin("agents")
        original = {"left": ["clock", {"id": "weather", "units": "metric"}],
                    "right": ["tray"], "indicators": {"lidAwake": "~/bin/lid"}}
        bar = self.conf / "bar.json"
        bar.write_text(json.dumps(original))
        before = bar.read_bytes()
        self.registry()
        self.call("fabric-plugin", "hypr")
        self.assertEqual(self.read_bar(), original)
        self.assertEqual(bar.read_bytes(), before)
        self.assertNotIn("claude", self.entry_ids(self.read_bar()["left"]))
        self.assertNotIn("agents", self.entry_ids(self.read_bar()["left"]))

    def test_t08_explicit_later_enable_and_disable_survive_registry_reruns(self):
        self.make_plugin("agents")
        self.write_choices(["claude"])
        self.assertIn("agents", self.registry())
        self.call("fabric-plugin", "enable", "agents")
        choices = json.loads((self.conf / "plugins.json").read_text())
        self.assertIn("claude", choices["disabled"])
        self.assertNotIn("agents", choices["disabled"])
        self.assertTrue(self.registry()["agents"]["enabled"])
        self.assertTrue(self.registry()["agents"]["enabled"])
        self.call("fabric-plugin", "disable", "agents")
        self.assertFalse(self.registry()["agents"]["enabled"])
        self.assertFalse(self.registry()["agents"]["enabled"])

    def test_t09_fresh_state_and_user_decisions_are_isolated(self):
        self.make_plugin("agents")
        self.make_plugin("independent")
        fresh = self.registry()
        self.assertTrue(fresh["agents"]["enabled"])
        self.assertTrue(fresh["independent"]["enabled"])
        self.write_choices(["agents"])
        own = self.registry()
        self.assertFalse(own["agents"]["enabled"])
        self.assertTrue(own["independent"]["enabled"])
        other = self.other_env()
        other_fresh = self.registry(other)
        self.assertTrue(other_fresh["agents"]["enabled"])
        self.assertTrue(other_fresh["independent"]["enabled"])
        self.write_choices(["independent"], env=other)
        other_choices = self.registry(other)
        self.assertTrue(other_choices["agents"]["enabled"])
        self.assertFalse(other_choices["independent"]["enabled"])
        own_again = self.registry()
        self.assertFalse(own_again["agents"]["enabled"])
        self.assertTrue(own_again["independent"]["enabled"])

    def test_m01_old_disable_leaves_independent_plugins_alone(self):
        self.make_plugin("agents", hypr=True)
        self.make_plugin("independent", hypr=True)
        self.write_choices(["claude"])
        before = (self.conf / "plugins.json").read_bytes()
        for _ in range(3):
            registry = self.registry()
            self.assertFalse(registry["agents"]["enabled"])
            self.assertTrue(registry["independent"]["enabled"])
        self.assertNotIn("agents/", self.bindings())
        self.assertEqual((self.conf / "plugins.json").read_bytes(), before)

    def test_m02_only_recorded_evidence_counts_as_a_later_enable(self):
        self.make_plugin("agents")
        self.write_choices(["claude", "agents"])
        # Taking the new id off the list is no proof of an explicit choice.
        self.write_choices(["claude"])
        self.assertFalse(self.registry()["agents"]["enabled"])
        self.call("fabric-plugin", "toggle", "agents")
        self.assertEqual(self.choices(), {"disabled": ["claude"], "enabled": ["agents"]})
        self.assertTrue(self.registry()["agents"]["enabled"])
        self.call("fabric-plugin", "disable", "agents")
        self.assertEqual(self.choices(), {"disabled": ["agents", "claude"]})
        self.call("fabric-plugin", "enable", "agents")
        self.assertTrue(self.registry()["agents"]["enabled"])
        # A hand-written contradiction stays off.
        (self.conf / "plugins.json").write_text('{"disabled":["agents","claude"],"enabled":["agents"],"mine":1}')
        self.assertFalse(self.registry()["agents"]["enabled"])
        self.call("fabric-plugin", "enable", "agents")
        self.assertEqual(self.choices()["mine"], 1)
        for raw in ('{"disabled":["claude"],"enabled":"agents"}', '{"disabled":["claude"],"enabled":[1]}'):
            (self.conf / "plugins.json").write_text(raw)
            self.call("fabric-plugin", "disable", "agents", ok=False)
            self.assertEqual((self.conf / "plugins.json").read_text(), raw)

    def test_m03_old_fork_replaces_the_packaged_plugin(self):
        fork = self.make_plugin("claude", root=self.own, hypr=True)
        self.make_plugin("agents", hypr=True)
        before = self.files(fork)
        registry = self.registry()
        self.assertTrue(registry["claude"]["enabled"])
        self.assertFalse(registry["agents"]["enabled"])
        self.assertEqual(registry["agents"]["supersededBy"], "claude")
        self.assertEqual(self.bindings().count("/keys.lua"), 1)
        # Both at once would be two copies. The refusal names the way out.
        for command in ("enable", "toggle", "fork"):
            p = self.call("fabric-plugin", command, "agents", ok=False)
            self.assertIn("claude", p.stderr)
        self.assertFalse((self.conf / "plugins.json").exists())
        # A switched off copy does not bring the packaged plugin back by itself.
        self.call("fabric-plugin", "disable", "claude")
        self.assertFalse(any(p["enabled"] for p in self.registry().values()))
        self.assertNotIn("keys.lua", self.bindings())
        self.call("fabric-plugin", "enable", "agents")
        registry = self.registry()
        self.assertEqual((registry["claude"]["enabled"], registry["agents"]["enabled"]), (False, True))
        self.assertEqual(self.bindings().count("/keys.lua"), 1)
        # The last decision wins, and an earlier one does not return later.
        self.call("fabric-plugin", "enable", "claude")
        registry = self.registry()
        self.assertEqual((registry["claude"]["enabled"], registry["agents"]["enabled"]), (True, False))
        self.call("fabric-plugin", "disable", "claude")
        self.assertFalse(any(p["enabled"] for p in self.registry().values()))
        self.assertEqual(self.files(fork), before)

    def test_m03_damaged_old_fork_does_not_reveal_the_packaged_plugin(self):
        fork = self.make_plugin("claude", root=self.own)
        self.make_plugin("agents", hypr=True)
        (fork / "plugin.json").write_text("{")
        registry = json.loads(self.call("fabric-plugin", "list", "--json").stdout)
        self.assertFalse(registry["agents"]["enabled"])
        shutil.rmtree(fork)
        fork.symlink_to(self.root / "unmounted")
        registry = json.loads(self.call("fabric-plugin", "list", "--json").stdout)
        self.assertFalse(registry["agents"]["enabled"])
        fork.unlink()
        self.assertTrue(self.registry()["agents"]["enabled"])

    def test_m03_two_personal_copies_are_reported_and_left_to_the_user(self):
        self.make_plugin("agents")
        forks = [self.make_plugin(name, root=self.own) for name in ("claude", "agents")]
        before = [self.files(f) for f in forks]
        p = self.call("fabric-plugin", "list", "--json")
        self.assertIn("both are on; disable one", p.stderr)
        self.assertTrue(all(p["enabled"] and p["own"] for p in json.loads(p.stdout).values()))
        self.call("fabric-plugin", "disable", "claude")
        self.assertFalse(self.registry()["agents"]["enabled"])
        self.call("fabric-plugin", "enable", "agents")
        registry = self.registry()   # no longer ambiguous, so no warning
        self.assertEqual((registry["claude"]["enabled"], registry["agents"]["enabled"]), (False, True))
        self.assertEqual([self.files(f) for f in forks], before)

    def test_m03_a_former_id_is_not_offered_for_a_new_plugin(self):
        self.call("fabric-plugin", "new", "claude", ok=False)
        self.assertFalse((self.own / "claude").exists())
        self.call("fabric-plugin", "new", "unrelated")

    def test_new_texts_name_the_shell_restart(self):
        # 07d finding 2: the generated texts promised menu rows and commands
        # at the next menu open. The shell re-reads the list only on a
        # plugins.json, features.json or stamp change, so a new plugin and
        # later changes to it show after fabric-shell-restart.
        edit = self.root / "stubs" / "fabric-edit"
        edit.write_text("#!/bin/sh\nexit 0\n")
        edit.chmod(0o755)
        self.call("fabric-plugin", "new", "mine")
        readme = (self.own / "mine/README.md").read_text()
        self.assertIn("fabric-shell-restart", readme)
        self.assertNotIn("next time the menu opens", readme)
        self.call("fabric-plugin", "act", "on", "+new", input="prompted\n")
        prompt = (self.own / "prompted/PROMPT.md").read_text()
        self.assertIn("fabric-shell-restart", prompt)
        self.assertNotIn("next time the menu opens", prompt)

    def test_m08_personal_manifests_declare_no_renames(self):
        self.make_plugin("agents")
        self.make_plugin("independent")
        mine = self.make_plugin("mine", root=self.own)
        manifest = json.loads((mine / "plugin.json").read_text())
        manifest.update(renamedFrom=["independent"], renamedTo="agents", supersededBy="agents")
        (mine / "plugin.json").write_text(json.dumps(manifest))
        self.write_choices(["mine"])
        registry = self.registry()
        self.assertTrue(registry["agents"]["enabled"])
        self.assertTrue(registry["independent"]["enabled"])
        self.assertFalse({"renamedFrom", "renamedTo", "supersededBy"} & registry["mine"].keys())
        self.assertNotIn("renamedFrom", registry["independent"])

    def test_m08_untrustworthy_index_activates_nothing(self):
        self.make_plugin("agents")
        self.write_choices(["claude"])
        good = self.index.read_text()
        for bad in ("", "[]", '{"agents":{"renamedFrom":"claude"}}', '{"agents":{"renamedFrom":["../x"]}}',
                    '{"agents":{"renamedFrom":["agents"]}}',                                   # itself
                    '{"agents":{"renamedFrom":["claude"]},"other":{"renamedFrom":["claude"]}}',  # two successors
                    '{"agents":{"renamedFrom":["other"]},"other":{"renamedFrom":["agents"]}}'):  # a cycle
            self.index.write_text(bad)
            p = self.call("fabric-plugin", "list", "--json")
            self.assertIn("plugin renames unknown", p.stderr)
            self.assertFalse(json.loads(p.stdout)["agents"]["enabled"])
            self.call("fabric-plugin", "enable", "agents", ok=False)
            self.assertEqual(self.choices(), {"disabled": ["claude"]})
        self.index.write_text(good)
        self.assertFalse(self.registry()["agents"]["enabled"])

    def test_m08_shipped_rename_reaches_the_generated_index(self):
        index = self.root / "shipped.json"
        subprocess.run(["make", "-s", "plugin-index", f"OUT={index}"], cwd=self.repo, check=True)
        shipped = json.loads(index.read_text())
        self.assertEqual({k: v["renamedFrom"] for k, v in shipped.items() if v["renamedFrom"]},
                         {"agents": ["claude"]})
        manifest = json.loads((self.repo / "plugins/agents/plugin.json").read_text())
        self.assertIn("fabric-plugin-claude", manifest["package"]["replaces"])

    # What a root-owned index can look like when it is not the packaged one.
    # None is a missing file.
    MALFORMED = (None, "", "{", "[]", "null", "{}", '{"agents":[]}',
                 '{"agents":{"renamedFrom":["claude"]},"agents":{"renamedFrom":["claude"]}}',
                 '{"agents":{"renamedFrom":["claude"]},"../x":{}}',
                 '{"agents":{"renamedFrom":"claude"}}', '{"agents":{"renamedFrom":null}}',
                 '{"agents":{"renamedFrom":[["claude"]]}}', '{"agents":{"renamedFrom":["claude","claude"]}}',
                 '{"agents":{"renamedFrom":["claude"]},"independent":{"renamedFrom":["claude"]}}',
                 '{"agents":{"renamedFrom":["claude","agents"]}}',
                 '{"agents":{"renamedFrom":["claude","independent"]},"independent":{"renamedFrom":["agents"]}}')
    # Well-formed, but contradicted by the installed plugin's own manifest.
    INCOMPLETE = ('{"other":{}}', '{"independent":{"renamedFrom":[]}}',
                  '{"agents":{},"independent":{}}', '{"agents":{"renamedFrom":[]},"independent":{}}',
                  '{"agents":{"renamedFrom":["older"]},"independent":{}}',
                  '{"agents":{"renamedFrom":[]},"independent":{"renamedFrom":["claude"]}}')

    def package(self, plugin_id, **extra):
        """An installed system plugin with the metadata its package ships."""
        d = self.make_plugin(plugin_id, hypr=True)
        manifest = json.loads((d / "plugin.json").read_text())
        manifest.update(extra)
        (d / "plugin.json").write_text(json.dumps(manifest))
        return d

    def package_agents(self):
        return self.package("agents", renamedFrom=["claude"], package={"replaces": ["fabric-plugin-claude"]})

    def set_index(self, raw):
        self.index.unlink(missing_ok=True)
        if raw is not None:
            self.index.write_text(raw)

    def listing(self):
        p = self.call("fabric-plugin", "list", "--json")
        return json.loads(p.stdout), p.stderr

    def record_commands(self):
        """Let the package and privilege doubles succeed and log what ran."""
        log = self.root / "commands"
        for name in ("pacman", "sudo"):
            (self.root / "stubs" / name).write_text(f'#!/bin/sh\necho "{name} $*" >>"{log}"\n')
        self.delivery.write_text(f'#!/bin/sh\necho "delivery $*" >>"{log}"\n')
        return log

    def test_i01_to_i06_unreliable_index_keeps_an_old_disable(self):
        self.check_unreliable({"disabled": ["claude"]}, False, self.MALFORMED + self.INCOMPLETE)

    def test_i06_unreliable_index_keeps_an_explicit_enable(self):
        self.check_unreliable({"disabled": ["claude"], "enabled": ["agents"], "mine": 1}, True,
                              (None, "{", "{}") + self.INCOMPLETE[:3])

    def check_unreliable(self, choices, agents, indexes):
        self.package_agents()
        self.package("independent")
        good = self.index.read_text()
        log = self.record_commands()
        file = self.conf / "plugins.json"
        file.write_text(json.dumps(choices))
        before = self.registry()
        self.assertEqual((before["agents"]["enabled"], before["independent"]["enabled"]), (agents, True))
        self.call("fabric-plugin", "hypr")
        bindings = (self.conf / "hypr/plugins.lua").read_text()
        raw, state = file.read_bytes(), self.files(self.xdg_state)
        for bad in indexes:
            with self.subTest(index=bad):
                self.set_index(bad)
                registry, stderr = self.listing()
                self.assertFalse(registry["agents"]["enabled"])
                self.assertFalse(registry["independent"]["enabled"])
                self.assertIn("plugin renames unknown", stderr)
                self.assertNotIn("keys.lua", self.bindings())
                for command, plugin in (("enable", "agents"), ("toggle", "agents"), ("disable", "independent")):
                    p = self.call("fabric-plugin", command, plugin, ok=False)
                    self.assertIn("plugin renames unknown", p.stderr)
                self.call(*self.helper, "disable", "plugins", "agents", ok=False)
                # Everything looks off. Del must not read that as "uninstall".
                for what in ("on", "off"):
                    self.call("fabric-plugin", "act", what, "agents", ok=False, input="y\n")
                p = self.call("fabric-plugin", "adopt", "--check", ok=False)
                self.assertEqual(p.returncode, 2)
                self.call("fabric-plugin", "adopt", ok=False)
                self.assertFalse(log.exists(), log.exists() and log.read_text())
                self.assertEqual(file.read_bytes(), raw)
                self.assertEqual(self.files(self.xdg_state), state)
                self.set_index(good)
                self.assertEqual(self.registry(), before)
                self.assertEqual(self.bindings(), bindings)
        # After the repair legitimate changes work again.
        self.call("fabric-plugin", "disable", "independent")
        self.call("fabric-plugin", "disable", "agents")
        self.assertEqual(self.choices(), dict({k: v for k, v in choices.items() if k != "enabled"},
                                              disabled=["agents", "claude", "independent"]))
        self.call("fabric-plugin", "enable", "agents")
        self.assertTrue(self.registry()["agents"]["enabled"])

    def test_i05_unreliable_index_creates_no_personal_plugin(self):
        self.package_agents()
        for bad in (None, "{}", '{"other":{}}'):
            self.set_index(bad)
            self.call("fabric-plugin", "new", "claude", ok=False)
            self.call("fabric-plugin", "fork", "agents", ok=False)
            self.assertEqual(list(self.own.iterdir()), [])

    def test_switching_is_the_users_own_and_takes_the_units_along(self):
        self.package_agents()
        self.package("talk", units=["talk.service", "unused.timer"], tier="addon")
        log = self.record_removal([])
        units = self.root / "units"
        units.mkdir()
        (units / "talk.service").touch()
        (self.root / "stubs/systemctl").write_text(f"""#!/bin/bash
[[ $1 == --user ]] || exit 9
for u; do :; done
case $2 in
  is-enabled) [[ -e "{units}/$u" ]] ;;
  enable) echo "on $u" >>"{log}"; touch "{units}/$u" ;;
  disable) echo "off $u" >>"{log}"; rm "{units}/$u" ;;
esac
""")
        (self.root / "stubs/systemctl").chmod(0o755)
        self.call("fabric-plugin", "act", "off", "talk", input="y\n")
        self.assertFalse(self.registry()["talk"]["enabled"])
        self.call("fabric-plugin", "act", "on", "talk")
        self.assertTrue(self.registry()["talk"]["enabled"])
        # Neither asked for a password; the unit nobody set up stayed alone.
        self.assertEqual(log.read_text().split("\n"), ["off talk.service", "on talk.service", ""])

    def test_roles_follow_the_switch_and_yours_wins(self):
        role = {"image-annotator": {"command": "draw"}}
        self.package_agents()
        self.package("paint", roles=role)
        self.assertEqual(self.call("fabric-plugin", "role", "image-annotator").stdout, "draw\n")
        self.make_plugin("zz", root=self.own, roles={"image-annotator": {"command": "mine"}})
        self.assertEqual(self.call("fabric-plugin", "role", "image-annotator").stdout, "mine\n")
        self.call("fabric-plugin", "disable", "zz")
        self.call("fabric-plugin", "disable", "paint")
        p = self.call("fabric-plugin", "role", "image-annotator", ok=False)
        self.assertEqual((p.returncode, p.stdout), (1, ""))

    def test_unknown_key_is_named(self):
        self.package_agents()
        self.make_plugin("mine", root=self.own, comands=[], indicators=[{"id": "x"}])
        p = self.call("fabric-plugin", "list", "--json")
        self.assertIn("mine: unknown key 'comands'", p.stderr)
        self.assertIn("mine: invalid indicators[0]", p.stderr)

    def record_removal(self, installed):
        """pacman answers -Q from the installed set; every call is logged."""
        log = self.root / "commands"
        stubs = self.root / "stubs"
        (self.root / "installed").write_text("".join(f"{p}\n" for p in installed))
        (stubs / "pacman").write_text(
            "#!/bin/sh\n"
            f'echo "pacman $*" >>"{log}"\n'
            'if [ "$1" = "-Q" ]; then\n'
            f'  grep -qxF -- "$2" "{self.root}/installed" && exit 0\n'
            "  exit 1\n"
            "fi\n"
            "exit 0\n")
        for name in ("sudo", "gio"):
            (stubs / name).write_text(f'#!/bin/sh\necho "{name} $*" >>"{log}"\n')
        for name in ("pacman", "sudo", "gio"):
            (stubs / name).chmod(0o755)
        return log

    def test_i02_package_removal_needs_a_reliable_index(self):
        # 07c1 finding 2: remove reached the confirmation with a damaged index,
        # and with {} no longer named the packages that require this one.
        self.package_agents()
        self.package("independent")
        good = self.index.read_text()
        log = self.record_removal(["fabric-plugin-agents", "fabric-plugin-independent"])
        for bad in self.MALFORMED + self.INCOMPLETE:
            with self.subTest(index=bad):
                self.set_index(bad)
                # "y" would confirm the question if it were asked at all.
                p = self.call("fabric-plugin", "remove", "agents", ok=False, input="y\n")
                self.assertEqual(p.returncode, 1)
                self.assertIn("plugin renames unknown", p.stderr)
                self.assertFalse(log.exists(), log.exists() and log.read_text())
                self.set_index(good)
        # With a reliable index the removal is unchanged: question, then sudo.
        self.call("fabric-plugin", "remove", "agents", input="y\n")
        self.assertIn("sudo pacman -Rns fabric-plugin-agents", log.read_text())

    def test_i02_own_plugin_and_copy_stay_removable(self):
        # Your own plugins and copies touch no package, so they need no index.
        log = self.record_removal([])
        mine = self.make_plugin("mine", root=self.own)
        fork = self.make_plugin("claude", root=self.own)
        self.package_agents()
        for bad in (None, "", "{}", "{"):
            with self.subTest(index=bad):
                self.set_index(bad)
                for plugin in ("mine", "claude"):
                    p = self.call("fabric-plugin", "remove", plugin, input="y\n")
                    self.assertIn("removed from your plugins", p.stdout)
        text = log.read_text()
        self.assertIn(f"gio trash {mine}", text)
        self.assertIn(f"gio trash {fork}", text)
        self.assertNotIn("sudo", text)
        self.assertNotIn("pacman", text)

    def test_i03_missing_statement_is_no_statement(self):
        # An older package names what it replaces but not yet its former id.
        self.package("agents", package={"replaces": ["fabric-plugin-claude", "unrelated"]})
        self.write_choices(["claude"])
        self.set_index('{"agents":{"tier":"core"}}')
        registry, stderr = self.listing()
        self.assertFalse(registry["agents"]["enabled"])
        self.assertIn("plugin renames unknown", stderr)
        # The newer index knows the rename that the older package does not name.
        self.set_index('{"agents":{"renamedFrom":["claude"]}}')
        self.assertFalse(self.registry()["agents"]["enabled"])
        # An explicit "not renamed" makes it a mere package replacement.
        self.set_index('{"agents":{"renamedFrom":[]}}')
        self.assertTrue(self.registry()["agents"]["enabled"])

    def test_i03_independent_plugin_needs_no_rename(self):
        self.package("independent")
        self.write_choices(["claude"])
        for index in ('{"independent":{}}', '{"independent":{"renamedFrom":[]}}'):
            self.set_index(index)
            self.assertTrue(self.registry()["independent"]["enabled"])

    def test_i04_damaged_rename_in_an_installed_manifest(self):
        for value in ("claude", None, [1], ["../x"], {"claude": 1}):
            self.package("agents", renamedFrom=value)
            self.write_choices(["claude"])
            registry, stderr = self.listing()
            self.assertFalse(registry["agents"]["enabled"])
            self.assertIn("plugin renames unknown", stderr)

        self.package("agents", package={"replaces": 1})
        self.set_index('{"agents":{}}')
        self.assertIn("plugin renames unknown", self.listing()[1])

    def test_i07_catalogue_and_installed_set_may_differ(self):
        self.package_agents()
        self.package("retired")                       # installed, dropped from the catalogue
        self.make_plugin("mine", root=self.own)       # personal, never in it
        self.publish(agents=["claude"], independent=[], missing=["ancient"])
        registry = self.registry()
        self.assertEqual({k: p["enabled"] for k, p in registry.items()},
                         {"agents": True, "retired": True, "mine": True})
        self.call("fabric-plugin", "disable", "mine")
        self.call("fabric-plugin", "disable", "retired")
        self.assertEqual(self.choices(), {"disabled": ["mine", "retired"]})
        # A damaged neighbour is skipped as before and proves nothing.
        (self.system / "retired/plugin.json").write_text("{")
        registry, stderr = self.listing()
        self.assertTrue(registry["agents"]["enabled"])
        self.assertNotIn("plugin renames unknown", stderr)

    def test_i07_package_versions_differ_during_an_update(self):
        # New catalogue, former package not replaced yet.
        self.package("claude")
        self.write_choices(["claude"])
        self.assertFalse(self.registry()["claude"]["enabled"])
        self.call("fabric-plugin", "enable", "claude")
        self.assertTrue(self.registry()["claude"]["enabled"])
        # One rename later: the installed step in between is explained.
        shutil.rmtree(self.system / "claude")
        self.package_agents()
        self.write_choices(["claude"])
        self.publish(assistants=["claude", "agents"])
        registry, stderr = self.listing()
        self.assertNotIn("plugin renames unknown", stderr)
        self.assertIn("agents", registry)
        # Older catalogue, newer package: contradictory until the update ends.
        self.publish(claude=[])
        registry, stderr = self.listing()
        self.assertFalse(registry["agents"]["enabled"])
        self.assertIn("plugin renames unknown", stderr)

    def test_m09_damaged_choices_keep_the_carried_disable(self):
        self.make_plugin("agents")
        self.write_choices(["claude"])
        self.assertFalse(self.registry()["agents"]["enabled"])
        file = self.conf / "plugins.json"
        file.write_text('{"disabled":["cl')
        registry = json.loads(self.call("fabric-plugin", "list", "--json").stdout)
        self.assertFalse(registry["agents"]["enabled"])
        self.call("fabric-plugin", "enable", "agents", ok=False)
        self.assertEqual(file.read_text(), '{"disabled":["cl')
        self.write_choices(["claude"])
        self.call("fabric-plugin", "enable", "agents")
        file.unlink()
        registry = json.loads(self.call("fabric-plugin", "list", "--json").stdout)
        self.assertTrue(registry["agents"]["enabled"])


if __name__ == "__main__":
    unittest.main()
