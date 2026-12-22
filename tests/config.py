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

    def make_plugin(self, plugin_id, root=None, widget=None, version="1.0.0", hypr=False):
        root = self.system if root is None else root
        widget = widget or plugin_id
        qml = widget[:1].upper() + widget[1:] + ".qml"
        directory = root / plugin_id
        directory.mkdir(parents=True, exist_ok=True)
        manifest = dict(id=plugin_id,
                        name="Agents" if plugin_id in ("claude", "agents") else plugin_id,
                        version=version, api=1, tier="core", fromCore=True,
                        widgets={widget: qml})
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
