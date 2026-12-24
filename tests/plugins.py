"""The shell journal diagnosis of `fabric-plugin list --json`.

The real shell/Plugins.qml runs unchanged in a private, offscreen Quickshell
engine without Wayland, a session bus or the installed Fabric OS; the root
(shell.qml) is a probe. A `fabric-plugin` double answers every run with its
own stdout, stderr, exit code and optional delay, and two cases run the real
command against a damaged and a healthy index. console.warn reaches the
engine log, which is what the shell's journal captures.
"""
import json
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
ANSI = re.compile(r"\x1b\[[0-9;?]*[ -/]*[@-~]")
PROBE_ONCE = """
import QtQuick
import Quickshell
import qs
ShellRoot {
  // The singleton (and with it the list process) is created on first
  // access, so the probe reads the registry once right away.
  property var firstRead
  Timer {
    running: true; repeat: true; interval: 50
    property int ticks: 0
    onTriggered: {
      if (++ticks === 1) firstRead = Plugins.registry
      if (ticks < 30) return
      console.log("RESULT " + JSON.stringify(Plugins.registry))
      Qt.exit(75)
    }
  }
}
"""
PROBE_REFRESH = """
import QtQuick
import Quickshell
import qs
ShellRoot {
  property var firstRead
  Timer {
    running: true; repeat: true; interval: 50
    property int ticks: 0
    onTriggered: {
      if (++ticks === 1) firstRead = Plugins.registry
      // Let the first read finish, then ask for one re-read.
      if (ticks === 10) Plugins.refresh()
      if (ticks < 30) return
      console.log("RESULT " + JSON.stringify(Plugins.registry))
      Qt.exit(75)
    }
  }
}
"""
PROBE_CHANGE = """
import QtQuick
import Quickshell
import Quickshell.Io
import qs
ShellRoot {
  property var firstRead
  Process {
    id: writer
    command: ["sh", "-c", "printf '{\\"disabled\\":[]}' > \\""
              + Quickshell.env("XDG_CONFIG_HOME") + "/fabric/plugins.json\\""]
    running: false
  }
  Timer {
    running: true; repeat: true; interval: 50
    property int ticks: 0
    onTriggered: {
      if (++ticks === 1) firstRead = Plugins.registry
      // Change the watched file while the first read is still running.
      if (ticks === 3) writer.running = true
      if (ticks < 40) return
      console.log("RESULT " + JSON.stringify(Plugins.registry))
      Qt.exit(75)
    }
  }
}
"""
STUB = """#!/bin/sh
d=$PLUGIN_STUB_DIR
n=$(cat "$d/count" 2>/dev/null || echo 0)
n=$((n+1))
echo "$n" > "$d/count"
echo "run $n" >>"$PLUGIN_STUB_CALLS"
if [ -f "$d/delay.$n" ]; then sleep "$(cat "$d/delay.$n")"; fi
cat "$d/out.$n" 2>/dev/null
cat "$d/err.$n" >&2 2>/dev/null
code=$(cat "$d/code.$n" 2>/dev/null)
exit "${code:-0}"
"""
DIAGNOSIS = ("fabric-config: plugin-index.json: missing, invalid or incomplete, "
             "plugin renames unknown\n")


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
        stubs = self.root / "stubs"
        stubs.mkdir()
        (stubs / "fabric-plugin").write_text(STUB)
        (stubs / "fabric-plugin").chmod(0o755)
        self.index = self.root / "plugin-index.json"
        self.calls = self.root / "calls"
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
            PLUGIN_STUB_DIR=str(self.root),
            PLUGIN_STUB_CALLS=str(self.calls),
        )

    @staticmethod
    def answer(stdout="", stderr="", code=0, delay=0):
        return (stdout, stderr, code, delay)

    def answers(self, *runs):
        """One answer tuple per run, numbered from 1."""
        for i, (out, err, code, delay) in enumerate(runs, 1):
            (self.root / f"out.{i}").write_text(out)
            (self.root / f"err.{i}").write_text(err)
            (self.root / f"code.{i}").write_text(str(code))
            if delay:
                (self.root / f"delay.{i}").write_text(str(delay))

    def run_shell(self, env=None, probe=PROBE_ONCE):
        (self.conf / "quickshell/fabric/shell.qml").write_text(probe)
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

    def warnings(self, output):
        """The journal warning lines about the list command, without ANSI."""
        return [line for line in ANSI.sub("", output).splitlines()
                if "WARN" in line and "fabric-plugin list:" in line]

    def real_env(self):
        """The real fabric-plugin instead of the double."""
        env = dict(self.env)
        env["PATH"] = f"{REPO}/bin:/usr/bin"
        return env

    def test_healthy_run_stays_silent(self):
        registry = {"agents": {"enabled": True, "name": "Agents"}}
        self.answers(self.answer(json.dumps(registry)))
        output = self.run_shell()
        self.assertEqual(self.result(output), registry)
        self.assertEqual(self.warnings(output), [])

    def test_diagnosis_reaches_the_journal(self):
        self.answers(self.answer("{}", DIAGNOSIS + "fabric-config: configuration: operation refused\n", 1))
        output = self.run_shell()
        self.assertEqual(self.result(output), {})
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1)
        self.assertIn("plugin-index.json", warned[0])
        self.assertIn("plugin renames unknown", warned[0])

    def test_diagnosis_is_bounded_and_without_ansi(self):
        self.answers(self.answer("{}", "\x1b[31m" + "x" * 5000 + "\x1b[0m\n", 1))
        output = self.run_shell()
        raw = [line for line in output.splitlines()
               if "WARN" in line and "fabric-plugin list:" in line]
        self.assertEqual(len(raw), 1)
        # Judge the product's diagnosis, not Quickshell's own coloured log
        # prefix or an unrelated engine warning about the installed Qt.
        message = raw[0].split("fabric-plugin list:", 1)[1]
        self.assertIsNone(ANSI.search(message))
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1)
        self.assertIn("x" * 400, warned[0])
        self.assertNotIn("x" * 401, message)

    def test_failure_without_output_is_reported(self):
        self.answers(self.answer("", "", 3))
        output = self.run_shell()
        self.assertEqual(self.result(output), {})
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1)
        self.assertIn("failed with exit 3", warned[0])

    def test_invalid_response_is_still_reported(self):
        self.answers(self.answer("not json"))
        output = self.run_shell()
        self.assertEqual(self.result(output), {})
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1)
        self.assertIn("invalid response", warned[0])

    def test_reread_still_runs_the_command_again(self):
        self.answers(self.answer("{}"))
        self.run_shell(probe=PROBE_REFRESH)
        # The probe asks for one refresh; an external stamp change could add
        # more reads, so only the second read is asserted.
        runs = len(self.calls.read_text().splitlines())
        self.assertGreaterEqual(runs, 2)

    def test_real_command_with_damaged_index_diagnoses(self):
        self.index.write_text("{")
        output = self.run_shell(self.real_env())
        self.assertEqual(self.result(output), {})
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1)
        self.assertIn("plugin-index.json", warned[0])
        self.assertIn("plugin renames unknown", warned[0])

    def test_real_command_healthy_is_silent(self):
        subprocess.run(["make", "-s", "plugin-index", f"OUT={self.index}"],
                       cwd=REPO, check=True)
        env = self.real_env()
        env["FABRIC_PLUGIN_SYSTEM"] = str(REPO / "plugins")
        output = self.run_shell(env)
        self.assertIn("agents", self.result(output))
        self.assertEqual(self.warnings(output), [])

    # --- Each run is judged by its own exit code and output only ---

    def test_diagnosis_then_silent_failure_reports_both(self):
        self.answers(self.answer("{}", DIAGNOSIS, 1), self.answer("", "", 3))
        output = self.run_shell(probe=PROBE_REFRESH)
        warned = self.warnings(output)
        self.assertEqual(len(warned), 2, output)
        self.assertEqual(sum("plugin renames unknown" in line for line in warned), 1)
        self.assertEqual(sum("failed with exit 3" in line for line in warned), 1)

    def test_silent_failure_then_healthy_reports_once(self):
        self.answers(self.answer("", "", 3),
                     self.answer('{"agents":{"enabled":true}}'))
        output = self.run_shell(probe=PROBE_REFRESH)
        self.assertEqual(self.result(output), {"agents": {"enabled": True}})
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1, output)
        self.assertIn("failed with exit 3", warned[0])

    def test_healthy_then_silent_failure_reports_once(self):
        self.answers(self.answer('{"agents":{"enabled":true}}'), self.answer("", "", 3))
        output = self.run_shell(probe=PROBE_REFRESH)
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1, output)
        self.assertIn("failed with exit 3", warned[0])

    def test_healthy_then_failure_with_diagnosis_reports_the_diagnosis(self):
        self.answers(self.answer('{"agents":{"enabled":true}}'),
                     self.answer("{}", "fabric-config: weather: invalid or missing plugin.json\n", 1))
        output = self.run_shell(probe=PROBE_REFRESH)
        warned = self.warnings(output)
        self.assertEqual(len(warned), 1, output)
        self.assertIn("weather", warned[0])
        self.assertNotIn("failed with exit", output)

    def test_two_silent_failures_each_report_once(self):
        self.answers(self.answer("", "", 3), self.answer("", "", 3))
        output = self.run_shell(probe=PROBE_REFRESH)
        warned = self.warnings(output)
        self.assertEqual(len(warned), 2, output)
        self.assertEqual(sum("failed with exit 3" in line for line in warned), 2)

    def test_change_during_a_running_read_restarts_pending(self):
        # A change notification while the list still runs defers the re-read;
        # the deferred run is judged by its own output only.
        fabric = self.conf / "fabric"
        fabric.mkdir(parents=True)
        (fabric / "plugins.json").write_text('{"disabled":[]}')
        self.answers(self.answer("{}", DIAGNOSIS, 1, delay=1), self.answer("", "", 3))
        output = self.run_shell(probe=PROBE_CHANGE)
        self.assertEqual(len(self.calls.read_text().splitlines()), 2)
        warned = self.warnings(output)
        self.assertEqual(len(warned), 2, output)
        self.assertEqual(sum("plugin renames unknown" in line for line in warned), 1)
        self.assertEqual(sum("failed with exit 3" in line for line in warned), 1)


if __name__ == "__main__":
    unittest.main()
