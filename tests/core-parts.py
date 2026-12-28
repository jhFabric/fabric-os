"""What became part of the core (ADR 0021): launcher commands, firewall rows,
crash notices; the offers in the menu and the states in the plugin list."""
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(REPO / "share/python"))
import fabric_config  # noqa: E402

GONE = ("commands", "firewall", "crash")


class Core(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.conf = self.root / ".config/fabric"
        self.conf.mkdir(parents=True)
        self.stubs = self.root / "stubs"
        self.stubs.mkdir()
        self.index = self.root / "index.json"
        subprocess.run(["make", "-s", "plugin-index", f"OUT={self.index}"], cwd=REPO, check=True)
        self.system = self.root / "plugins"
        self.system.mkdir()
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, LANG="C.UTF-8", PATH=f"{self.stubs}:{REPO}/bin:/usr/bin",
                        FABRIC_SH=str(REPO / "share/sh"), FABRIC_PLUGIN_SYSTEM=str(self.system),
                        FABRIC_PLUGIN_INDEX=str(self.index))

    def stub(self, name, body):
        (self.stubs / name).write_text("#!/bin/bash\n" + body + "\n")
        (self.stubs / name).chmod(0o755)

    def run_(self, *args):
        p = subprocess.run(args, env=self.env, capture_output=True, text=True, timeout=15)
        self.assertEqual(p.returncode, 0, p.stdout + p.stderr)
        return p.stdout

    def plugin(self, id_, folder=None, **keys):
        d = (folder or self.system) / id_
        d.mkdir(parents=True)
        (d / "plugin.json").write_text(json.dumps(dict(id=id_, name=id_, version="1.0.0", api=1, tier="core") | keys))

    def test_commands_file(self):
        rows = json.loads((REPO / "share/config/commands.json").read_text())["commands"]
        self.assertTrue(all(map(fabric_config.command, rows)))
        self.assertEqual(len({c["id"] for c in rows}), len(rows))

    def test_commands_without_any_plugin(self):
        listed = self.run_("fabric-command", "list")
        self.assertIn("Lock\t", listed)
        # The user's change by id, and a plugin's (such as a copy of the old one) before Fabric's.
        (self.conf / "commands.json").write_text(json.dumps({"commands": [{"id": "lock", "hidden": True}]}))
        self.plugin("commands", self.root / ".local/share/fabric/plugins",
                    commands=[{"id": "suspend", "name": "My suspend", "command": "true"}])
        listed = self.run_("fabric-command", "list")
        self.assertNotIn("\tlock\t", listed)
        self.assertEqual([l.split("\t")[0] for l in listed.splitlines() if "\tsuspend\t" in l], ["My suspend"])

    def test_package_takes_over(self):
        info = (REPO / "pkg/fabric-os/PKGBUILD").read_text()
        for id_ in GONE:
            self.assertFalse((REPO / "plugins" / id_).exists())
            self.assertIn(f"fabric-plugin-{id_}", info.split("replaces=(")[1].split(")")[0])

    def test_crash_choice_survives(self):
        self.stub("journalctl", 'echo asked >>"$HOME/journal"')
        (self.conf / "plugins.json").write_text('{"disabled": ["crash"]}')
        self.run_("fabric-crash-watch")
        self.assertFalse((self.root / "journal").exists())
        (self.conf / "plugins.json").write_text('{"disabled": ["weather"]}')
        self.run_("fabric-crash-watch")
        self.assertTrue((self.root / "journal").exists())
        self.assertIn("Wants=fabric-crash.service", (REPO / "system/systemd-user/fabric-session.target").read_text())

    def test_the_core_offers_no_plugin_by_name(self):
        menu = (REPO / "share/config/menu.json").read_text()
        for line in menu.splitlines():
            if "fabric-plugin" in line:
                self.assertRegex(line, r'fabric-plugin (act (on|off)|rows (core|extra|own))"')
        offers = {k: v["offer"] for k, v in json.loads(self.index.read_text()).items() if "offer" in v}
        self.assertEqual(set(offers), {"vm", "docker", "ollama"})
        for id_, offer in offers.items():
            node = offer
            while node.get("items"):
                self.assertEqual(len(node["items"]), 1)
                node = node["items"][0]
            self.assertEqual((node["id"], node["action"]), ("install", f"fabric-dialog fabric-plugin act on {id_}"))

    def test_states(self):
        self.plugin("ready", setup={"ready": "true", "run": "true"})
        self.plugin("raw", setup={"ready": "false", "run": "true"})
        self.plugin("login", setup={"ready": "false", "run": "true", "pending": "true"})
        self.plugin("lonely", requires=["nothere"])
        self.plugin("quiet", setup={"ready": "false", "run": "true"})
        (self.conf / "plugins.json").write_text('{"disabled": ["quiet"]}')
        rows = {l.split("\t")[2]: l.split("\t")[1] for l in self.run_("fabric-plugin", "rows", "core").splitlines()}
        self.assertEqual({k: rows[k] for k in ("ready", "raw", "login", "lonely", "quiet")},
                         {"ready": "on", "raw": "on · not set up", "login": "on · log out to finish",
                          "lonely": "on · needs nothere", "quiet": "off"})


if __name__ == "__main__":
    unittest.main()
