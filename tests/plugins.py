"""The shell journal diagnosis of `fabric-plugin list --json`.

The real shell/Plugins.qml runs unchanged in a private, offscreen Quickshell
engine without Wayland, a session bus or the installed Fabric OS; the root
(shell.qml) is a probe. A `fabric-plugin` double controls stdout, stderr and
the exit code, and two cases run the real command against a damaged and a
healthy index. console.warn reaches the engine log, which is what the shell's
journal captures.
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
  Timer {
    running: true; repeat: true; interval: 50
    property int ticks: 0
    onTriggered: {
      // Let the list process exit and both streams finish; ask for one
      // re-read in between to prove refresh still works.
      if (++ticks === 10) Plugins.refresh()
      if (ticks < 30) return
      console.log("RESULT " + JSON.stringify(Plugins.registry))
      Qt.exit(75)
    }
  }
}
"""
STUB = """#!/bin/sh
echo run >>"$PLUGIN_STUB_CALLS"
cat "$PLUGIN_STUB_OUT" 2>/dev/null
cat "$PLUGIN_STUB_ERR" >&2 2>/dev/null
code=$(cat "$PLUGIN_STUB_CODE" 2>/dev/null)
exit "${code:-0}"
"""


class Plugins(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.home = self.root / "home"
        self.conf = self.root / "config"
        self.state = self.root / "state"
        self.data = self.root / "data"
        self.runtime = self.root / "runtime"
        self.system = self.root / "system"
        for directory in (self.home, self.conf, self.state, self.data,
                          self.runtime, self.system):
            directory.mkdir(parents=True)
        self.runtime.chmod(0o700)
        shell = self.conf / "quickshell/fabric"
        shell.mkdir(parents=True)
        shutil.copy(REPO / "shell/Plugins.qml", shell)
        (shell / "shell.qml").write_text(PROBE)
        stubs = self.root / "stubs"
        stubs.mkdir()
        (stubs / "fabric-plugin").write_text(STUB)
        (stubs / "fabric-plugin").chmod(0o755)
        self.index = self.root / "plugin-index.json"
        self.calls = self.root / "calls"
        self.out = self.root / "out"
        self.err = self.root / "err"
        self.code = self.root / "code"
        self.env = dict(
            HOME=str(self.home),
            XDG_CONFIG_HOME=str(self.conf),
            XDG_STATE_HOME=str(self.state),
            XDG_DATA_HOME=str(self.data),
            XDG_RUNTIME_DIR=str(self.runtime),
            LANG="C.UTF-8",
            QT_QPA_PLATFORM="offscreen",
            PATH=f"{stubs}:{REPO}/bin:/usr/bin",
            FABRIC_SH=str(REPO / "share/sh"),
            FABRIC_PLUGIN_SYSTEM=str(self.system),
            FABRIC_PLUGIN_INDEX=str(self.index),
            PLUGIN_STUB_CALLS=str(self.calls),
            PLUGIN_STUB_OUT=str(self.out),
            PLUGIN_STUB_ERR=str(self.err),
            PLUGIN_STUB_CODE=str(self.code),
        )

    def stub(self, stdout="", stderr="", code=0):
        self.out.write_text(stdout)
        self.err.write_text(stderr)
        self.code.write_text(str(code))

    def run_shell(self, env=None):
        p = subprocess.run(["qs", "-n", "-c", "fabric"], env=env or self.env,
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, timeout=20)
        self.assertEqual(p.returncode, 75, p.stdout)
        return p.stdout

    def result(self, output):
        line = next(s for s in output.splitlines() if "RESULT " in s)
        # Quickshell may colour the line.
        shown, _ = json.JSONDecoder().raw_decode(line.split("RESULT ", 1)[1])
        return shown

    def real_env(self):
        """The real fabric-plugin instead of the double."""
        env = dict(self.env)
        env["PATH"] = f"{REPO}/bin:/usr/bin"
        return env

    def test_healthy_run_stays_silent(self):
        registry = {"agents": {"enabled": True, "name": "Agents"}}
        self.stub(stdout=json.dumps(registry))
        output = self.run_shell()
        self.assertEqual(self.result(output), registry)
        for warning in ("fabric-plugin list:", "failed with exit", "invalid response"):
            self.assertNotIn(warning, output)

    def test_diagnosis_reaches_the_journal(self):
        self.stub(stdout="{}", code=1, stderr=(
            "fabric-config: plugin-index.json: missing, invalid or incomplete, "
            "plugin renames unknown\n"
            "fabric-config: configuration: operation refused\n"))
        output = self.run_shell()
        self.assertEqual(self.result(output), {})
        self.assertIn("fabric-plugin list:", output)
        self.assertIn("plugin-index.json", output)
        self.assertIn("plugin renames unknown", output)

    def test_diagnosis_is_bounded_and_without_ansi(self):
        self.stub(stdout="{", code=1, stderr="\x1b[31m" + "x" * 5000 + "\x1b[0m\n")
        output = self.run_shell()
        self.assertIn("fabric-plugin list:", output)
        self.assertNotIn("\x1b[31m", output)
        self.assertIn("x" * 400, output)
        self.assertNotIn("x" * 401, output)

    def test_failure_without_output_is_reported(self):
        self.stub(code=3)
        output = self.run_shell()
        self.assertEqual(self.result(output), {})
        self.assertIn("failed with exit 3", output)

    def test_invalid_response_is_still_reported(self):
        self.stub(stdout="not json")
        output = self.run_shell()
        self.assertEqual(self.result(output), {})
        self.assertIn("invalid response", output)

    def test_reread_still_runs_the_command_again(self):
        self.stub(stdout="{}")
        self.run_shell()
        # The probe asks for one refresh; an external stamp change could add
        # more reads, so only the second read is asserted.
        runs = len(self.calls.read_text().splitlines())
        self.assertGreaterEqual(runs, 2)

    def test_real_command_with_damaged_index_diagnoses(self):
        self.index.write_text("{")
        output = self.run_shell(self.real_env())
        self.assertEqual(self.result(output), {})
        self.assertIn("plugin-index.json", output)
        self.assertIn("plugin renames unknown", output)

    def test_real_command_healthy_is_silent(self):
        subprocess.run(["make", "-s", "plugin-index", f"OUT={self.index}"],
                       cwd=REPO, check=True)
        env = self.real_env()
        env["FABRIC_PLUGIN_SYSTEM"] = str(REPO / "plugins")
        output = self.run_shell(env)
        self.assertIn("agents", self.result(output))
        for warning in ("fabric-plugin list:", "failed with exit", "invalid response",
                        "plugin renames unknown"):
            self.assertNotIn(warning, output)


if __name__ == "__main__":
    unittest.main()
