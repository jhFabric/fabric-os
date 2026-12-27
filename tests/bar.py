"""Resolve bar entries across a plugin rename with the shell's own QML.

Plugins.qml, BarLayout.qml, JsonFile.qml and BarItem.qml run unchanged in a
private, offscreen Quickshell engine without Wayland, a session bus or the
installed Fabric OS. The root (shell.qml) is a probe and the built-in widgets
are empty.
"""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
PROBE = """
import QtQuick
import Quickshell
import qs
ShellRoot {
  Item {
    Repeater { id: left; model: BarLayout.left; delegate: entry }
    Repeater { id: center; model: BarLayout.center; delegate: entry }
    Repeater { id: right; model: BarLayout.right; delegate: entry }
  }
  Component {
    id: entry
    BarItem { required property var modelData; spec: modelData; screen: null }
  }
  Timer {
    running: true; repeat: true; interval: 50
    property int settled: 0
    onTriggered: {
      if (!Object.keys(Plugins.registry).length || !BarLayout.left.length || ++settled < 4) return
      const shown = []
      for (const group of [left, center, right])
        for (let i = 0; i < group.count; i++) {
          const cell = group.itemAt(i), item = cell.children[0].item
          shown.push(item && cell.shown ? [item.source, item.custom] : null)
        }
      console.log("RESULT " + JSON.stringify(shown))
      Qt.exit(75)
    }
  }
}
"""


class Bar(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.system = self.root / "system"
        self.own = self.root / ".local/share/fabric/plugins"
        self.conf = self.root / ".config/fabric"
        self.conf.mkdir(parents=True)
        shell = self.root / ".config/quickshell/fabric"
        (shell / "widgets").mkdir(parents=True)
        for name in ("Plugins.qml", "BarLayout.qml", "JsonFile.qml", "BarItem.qml"):
            shutil.copy(REPO / "shell" / name, shell)
        (shell / "components").mkdir()
        shutil.copy(REPO / "shell/components/Command.qml", shell / "components")
        # The built-in widgets need a compositor and take no part here.
        for f in (REPO / "shell/widgets").glob("*.qml"):
            (shell / "widgets" / f.name).write_text(
                f'import QtQuick\nItem {{ property var screen; property string source: "{f.stem}"; property string custom: "" }}\n')
        (shell / "shell.qml").write_text(PROBE)
        stubs = self.root / "stubs"
        stubs.mkdir()
        # JsonFile.qml names the installed helper. Run this checkout's.
        (stubs / "python3").write_text(
            '#!/bin/bash\n[[ $1 != /usr/share/fabric/* ]] || set -- "' + str(REPO)
            + '/share/${1#/usr/share/fabric/}" "${@:2}"\nexec /usr/bin/python3 "$@"\n')
        for name in ("pacman", "sudo", "hyprctl", "notify-send"):
            (stubs / name).write_text("#!/bin/sh\nexit 99\n")
        for f in stubs.iterdir():
            f.chmod(0o755)
        self.index = self.root / "index.json"
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, LANG="C.UTF-8",
                        QT_QPA_PLATFORM="offscreen", PATH=f"{stubs}:{REPO}/bin:/usr/bin",
                        FABRIC_SH=str(REPO / "share/sh"), FABRIC_PLUGIN_SYSTEM=str(self.system),
                        FABRIC_PLUGIN_INDEX=str(self.index))
        self.plugin(self.system, "agents", renamedFrom=["claude"])
        self.plugin(self.system, "neighbour")
        subprocess.run(["make", "-s", "plugin-index", f"OUT={self.index}", f"PLUGINS={self.system}"],
                       cwd=REPO, check=True)

    def plugin(self, root, name, **extra):
        d = root / name
        d.mkdir(parents=True)
        source = f"{'own' if root == self.own else 'system'} {name}"
        (d / "Widget.qml").write_text(
            f'import QtQuick\nItem {{ property string source: "{source}"; property string custom: "" }}\n')
        (d / "plugin.json").write_text(json.dumps(dict(
            id=name, name=name, version="1.0.0", api=1, widgets={name: "Widget.qml", "extra": "Widget.qml"}, **extra)))

    def cli(self, *args):
        subprocess.run(["fabric-plugin", *args], env=self.env, check=True, timeout=8, capture_output=True)

    def probe(self):
        """What each entry of the current layout shows: (widget, its setting) or None."""
        p = subprocess.run(["qs", "-n", "-c", "fabric"], env=self.env, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, timeout=5)
        self.assertEqual(p.returncode, 75, p.stdout)
        line = next(s for s in p.stdout.splitlines() if "RESULT " in s)
        # Quickshell may colour the line.
        shown, _ = json.JSONDecoder().raw_decode(line.split("RESULT ", 1)[1])
        return shown

    def bar(self, left, right=(), disabled=None):
        layout = {"left": left, "center": [], "right": list(right)}
        file = self.conf / "bar.json"
        file.write_text(json.dumps(layout))
        if disabled is not None:
            (self.conf / "plugins.json").write_text(json.dumps({"disabled": disabled}))
        before = file.read_bytes()
        shown = self.probe()
        self.assertEqual(file.read_bytes(), before, "a layout is resolved, never rewritten")
        return shown

    NEW, NEXT, FORK = ["system agents", ""], ["system neighbour", ""], ["own claude", ""]

    def test_former_reference(self):
        self.assertEqual(self.bar(["neighbour", {"id": "claude", "custom": "kept"}], ["neighbour"]),
                         [self.NEXT, ["system agents", "kept"], self.NEXT])
        self.assertEqual(self.bar(["claude.claude", "neighbour", "claude.extra", "claude.unknown"]),
                         [self.NEW, self.NEXT, self.NEW, None])

    def test_current_reference(self):
        self.assertEqual(self.bar([{"id": "agents", "custom": "kept"}, "neighbour"]),
                         [["system agents", "kept"], self.NEXT])

    def test_mixed_references_show_once_where_the_current_id_stands(self):
        self.assertEqual(self.bar(["claude", "neighbour"], [{"id": "agents", "custom": "kept"}]),
                         [None, self.NEXT, ["system agents", "kept"]])

    def test_absent_reference_stays_absent(self):
        self.assertEqual(self.bar(["neighbour"]), [self.NEXT])

    def test_disabled_and_enabled_again(self):
        self.assertEqual(self.bar(["claude", "agents", "neighbour"], disabled=["claude"]), [None, None, self.NEXT])
        self.cli("enable", "agents")
        self.assertEqual(self.bar(["claude", "neighbour"]), [self.NEW, self.NEXT])

    def test_former_fork(self):
        self.plugin(self.own, "claude", forkedFrom="0.4.0")
        self.assertEqual(self.bar(["claude", "neighbour"]), [self.FORK, self.NEXT])
        self.assertEqual(self.bar(["agents", "neighbour"]), [self.FORK, self.NEXT])
        self.assertEqual(self.bar(["agents", "neighbour", "claude"]), [None, self.NEXT, self.FORK])
        self.assertEqual(self.bar(["agents", "claude", "neighbour"], disabled=["claude"]), [None, None, self.NEXT])

    def test_current_fork(self):
        self.plugin(self.own, "agents", forkedFrom="0.5.0")
        self.assertEqual(self.bar(["claude", "neighbour"]), [["own agents", ""], self.NEXT])

    def changes(self, **sections):
        (self.conf / "bar.json").write_text(json.dumps(sections))
        return self.probe()

    def test_changes_to_the_shipped_sections(self):
        # Left and center stay as shipped; so would a widget added to right later.
        shown = self.changes(right={"remove": ["keyboard", "media", "bluetooth", "gone"], "add": [
            "agents", {"id": "neighbour", "after": "tray", "custom": "mine"}, {"id": "power", "before": "audio"},
            {"id": "network", "custom": "changed"}]})
        self.assertEqual(shown, [
            ["MenuButton", ""], ["Workspaces", ""], ["Clock", ""], None,
            ["Tray", ""], ["system neighbour", "mine"], ["Displays", ""], ["Power", ""], ["Audio", ""],
            ["Network", "changed"], self.NEW])

    def test_damaged_changes_keep_the_last_layout(self):
        good = self.changes(left={"add": ["agents"]})
        self.assertEqual(good[:3], [["MenuButton", ""], ["Workspaces", ""], self.NEW])
        self.assertEqual(self.changes(left={"ad": ["neighbour"]}), good)

    def test_missing_first_use_file_uses_shipped_layout(self):
        self.assertEqual(self.probe(), [
            ["MenuButton", ""], ["Workspaces", ""],
            ["Clock", ""], None,
            ["Tray", ""], ["KeyboardLayout", ""], ["Media", ""],
            ["Bluetooth", ""], ["Displays", ""], ["Audio", ""],
            ["Network", ""], ["Power", ""],
        ])

    def test_stored_empty_object_without_snapshot_uses_builtin_fallback(self):
        file = self.conf / "bar.json"
        file.write_text("{}")
        self.assertEqual(self.probe(), [
            ["MenuButton", ""], ["Workspaces", ""], ["Clock", ""],
            ["Tray", ""], ["Audio", ""], ["Network", ""], ["Power", ""],
        ])
        self.assertEqual(file.read_text(), "{}", "the damaged original is kept")

    def test_stored_empty_object_with_snapshot_uses_last_good_layout(self):
        file = self.conf / "bar.json"
        file.write_text(json.dumps({"left": ["agents"], "center": ["clock"], "right": ["neighbour"]}))
        expected = [self.NEW, ["Clock", ""], self.NEXT]
        self.assertEqual(self.probe(), expected)
        file.write_text("{}")
        self.assertEqual(self.probe(), expected)
        self.assertEqual(file.read_text(), "{}", "the damaged original is kept")


if __name__ == "__main__":
    unittest.main()
