"""The bar's switches: fabric-toggle and the indicators that show the states.

fabric-toggle, Run.qml and Indicators.qml run unchanged. Inhibitors, the night
light, the recorder, the process list and uwsm are doubles that record what
runs in the test's own folder, so nothing of the machine is seen or ended.
The indicators run in an offscreen Quickshell without Wayland or a session bus.
"""
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time
import unittest

REPO = Path(__file__).resolve().parents[1]
TOGGLE = str(REPO / "bin/fabric-toggle")
STAY = ("systemd-inhibit", "--what=idle:sleep:handle-lid-switch", "--who=Fabric OS",
        "--why=Stay awake", "--mode=block", "sleep", "infinity")

# A running "program": a line in $HOME/run, named after its process.
PROGRAM = 'echo "${0##*/} $*" >"$HOME/run/.$$"; mv "$HOME/run/.$$" "$HOME/run/$$"; exec sleep 60'
# The recorder ends on SIGINT, also as a background job, which ignores it.
RECORDER = PROGRAM.replace("exec sleep 60", "exec python3 -c 'import signal, time; "
                           "signal.signal(signal.SIGINT, signal.SIG_DFL); time.sleep(60)'")
# pgrep and pkill over those lines only.
PGREP = r"""
while (($#)); do case $1 in -u) shift 2 ;; -x|-f) mode=$1 pattern=$2; shift 2 ;; *) exit 2 ;; esac; done
found=1
for f in "$HOME"/run/*; do
  pid=${f##*/}
  state=$(sed 's/.*) //' "/proc/$pid/stat" 2>/dev/null) || continue
  [[ $state != Z* ]] || continue
  line=$(<"$f")
  [[ $mode == -x ]] && { name=${line%% *}; [[ ${name:0:15} == "$pattern" ]] || continue; }
  [[ $mode == -f ]] && { [[ $line =~ $pattern ]] || continue; }
  if [[ ${0##*/} == pkill ]]; then kill "$pid"; else echo "$pid"; fi
  found=0
done
exit $found"""
# The process list, names cut at 15 characters as the kernel does.
PS = r"""
for f in "$HOME"/run/*; do
  kill -0 "${f##*/}" 2>/dev/null || continue
  read -r name args <"$f"
  echo "${name:0:15} $name $args"
done
sleep "${PS_DELAY:-0}" """
UWSM = '[[ $1 == app && $2 == -- ]] || exit 2; shift 2; sleep "${UWSM_DELAY:-0}"; exec "$@"'

UWSM_APP = '[[ $1 == -- ]] || exit 2; shift; sleep "${UWSM_DELAY:-0}"; exec "$@"'


class Machine(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d = Path(tmp.name)
        self.stubs = self.d / "stubs"
        for folder in (self.stubs, self.d / "run", self.d / "runtime"):
            folder.mkdir(mode=0o700)
        for name, body in (("systemd-inhibit", PROGRAM), ("hyprsunset", PROGRAM), ("gpu-screen-recorder", RECORDER),
                           ("pgrep", PGREP), ("pkill", PGREP), ("ps", PS), ("uwsm", UWSM), ("uwsm-app", UWSM_APP),
                           ("fabric-reminder", "echo 0"), ("notify-send", "exit 0")):
            path = self.stubs / name
            path.write_text(f"#!/bin/bash\n{body}\n")
            path.chmod(0o700)
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=str(self.d / "runtime"),
                        XDG_CONFIG_HOME=str(self.d / ".config"), XDG_STATE_HOME=str(self.d / ".state"),
                        XDG_CACHE_HOME=str(self.d / ".cache"), XDG_DATA_HOME=str(self.d / ".data"),
                        LANG="C.UTF-8", PATH=f"{self.stubs}:{REPO}/bin:{REPO}/plugins/screenrecord/bin:/usr/bin")
        # A login shell must not put a real command before its double.
        for name in ("systemd-inhibit", "pgrep", "pkill", "uwsm", "uwsm-app"):
            found = subprocess.run(["bash", "-lc", f"command -v {name}"], env=self.env, capture_output=True, text=True)
            self.assertEqual(found.stdout.strip(), str(self.stubs / name))
        self.addCleanup(lambda: [os.kill(pid, signal.SIGKILL) for pid in self.running()])

    def running(self, name=""):
        found = []
        for f in (self.d / "run").glob("[0-9]*"):
            try:
                state = Path(f"/proc/{f.name}/stat").read_text().rsplit(") ", 1)[1]
                if not state.startswith("Z") and f.read_text().startswith(name):
                    found.append(int(f.name))
            except OSError:
                pass
        return found

    def until(self, condition, seconds=5):
        end = time.monotonic() + seconds
        while not condition():
            self.assertLess(time.monotonic(), end, "timed out")
            time.sleep(0.02)

    def start(self, *argv):
        """A program someone else started, without any record of Fabric's."""
        p = subprocess.Popen(argv, env=self.env)
        self.addCleanup(p.wait)
        self.addCleanup(p.kill)
        self.until(lambda: p.pid in self.running())
        return p

    def toggle(self, *args, **env):
        p = subprocess.run([TOGGLE, *args], env=dict(self.env, **env), capture_output=True, text=True, timeout=30)
        self.assertEqual(p.returncode, 0, (args, p.stderr))
        return p.stdout


class Toggle(Machine):
    def test_on_twice_then_off(self):
        for _ in range(2):
            self.toggle("stay-awake", "on")
        self.until(lambda: self.running("systemd-inhibit"))
        self.assertEqual(len(self.running("systemd-inhibit")), 1)
        self.toggle("stay-awake", "off")
        self.assertEqual(self.running("systemd-inhibit"), [])
        self.assertEqual(self.toggle("status", "stay-awake"), "stay-awake off\n")

    def test_on_at_the_same_time(self):
        for name, program in (("stay-awake", "systemd-inhibit"), ("nightlight", "hyprsunset")):
            calls = [subprocess.Popen([TOGGLE, name, "on"], env=dict(self.env, UWSM_DELAY="0.2")) for _ in range(8)]
            self.assertEqual([c.wait(30) for c in calls], [0] * 8)
            time.sleep(0.5)
            self.assertEqual(len(self.running(program)), 1, name)
            self.toggle(name, "off")
            self.assertEqual(self.running(program), [], name)

    def test_on_returns_when_the_program_runs(self):
        self.toggle("nightlight", "on", UWSM_DELAY="0.4")
        self.assertEqual(len(self.running("hyprsunset")), 1)
        self.toggle("nightlight", "off")
        self.assertEqual(self.running("hyprsunset"), [])

    def test_orphaned_inhibitors(self):
        # Left by a second "on" before: running, but no longer recorded.
        orphans = [self.start(*STAY) for _ in range(2)]
        self.assertEqual(self.toggle("status", "stay-awake"), "stay-awake on\n")
        self.toggle("stay-awake", "off")
        for p in orphans:
            p.wait(5)
        self.assertEqual(self.running("systemd-inhibit"), [])

    def test_other_inhibitors_stay(self):
        others = [self.start("systemd-inhibit", "--what=handle-lid-switch", "--mode=block", "--who=jh-lid-awake",
                             "--why=Keep running with lid closed", "sleep", "4h"),
                  self.start(*STAY[:2], "--who=Player", *STAY[3:]),
                  self.start("systemd-inhibit", "--what=sleep", "--mode=delay", "--who=Fabric OS",
                             "--why=Lock the screen before sleeping", "sleep", "infinity")]
        self.assertEqual(self.toggle("status", "stay-awake"), "stay-awake off\n")
        self.toggle("stay-awake", "on")
        self.toggle("stay-awake", "off")
        self.assertEqual([p.poll() for p in others], [None] * 3)


# Clicks on the indicators and reports how long each new state took to show.
PROBE = """
import QtQuick
import Quickshell
import qs.widgets
ShellRoot {
  Indicators { id: bar }
  Timer {
    id: clock
    readonly property var steps: JSON.parse(Quickshell.env("STEPS"))
    property int step: -1
    property double since: Date.now()
    property var took: []
    running: true; repeat: true; interval: 10
    function click(s) {
      since = Date.now()
      if (s[1]) bar.switchOn(s[0]); else bar.switchOff(s[0])
    }
    onTriggered: {
      const waited = Date.now() - since
      if (step < 0) {
        if (waited < Number(Quickshell.env("FIRST_CLICK"))) return
      } else {
        const s = steps[step]
        if (Quickshell.env("LEAVE") !== "1" && bar.isOn(s[0]) !== s[1] && waited < 3000) return
        took.push(bar.isOn(s[0]) === s[1] ? waited : -1)
      }
      if (++step < steps.length) { click(steps[step]); return }
      console.log("RESULT " + JSON.stringify(took))
      Qt.exit(75)
    }
  }
}
"""
STUBS = {
    "Theme.qml": 'pragma Singleton\nimport QtQuick\nimport Quickshell\nSingleton { property int barHeight: 26; '
                 'property color base08; property color foreground; function glyph(c) { return "" } }\n',
    "Plugins.qml": "pragma Singleton\nimport QtQuick\nimport Quickshell\n"
                   "Singleton { property var registry: JSON.parse(Quickshell.env(\"PLUGINS\")) }\n",
    "BarLayout.qml": "pragma Singleton\nimport QtQuick\nimport Quickshell\nSingleton { "
                     "property var indicators: ({ lidAwake: Quickshell.env(\"LID\") || \"\" }); function expand(v) { return v } }\n",
    "components/BarButton.qml": "import QtQuick\nItem { property string text; property string tooltip; "
                                "property color textColor; property bool hovered; signal clicked(int button) }\n",
    "menu/Menu.qml": "pragma Singleton\nimport QtQuick\nimport Quickshell\nSingleton { function open(name) {} }\n",
    "notify/Notifications.qml": "pragma Singleton\nimport QtQuick\nimport Quickshell\n"
                                "Singleton { property bool dnd; function setDnd(on) { dnd = on } }\n",
}


class Indicators(Machine):
    def setUp(self):
        super().setUp()
        self.shell = self.d / ".config/quickshell/fabric"
        for name, text in dict(STUBS, **{"shell.qml": PROBE}).items():
            path = self.shell / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text)
        (self.shell / "widgets").mkdir()
        for name in ("Indicators.qml", "IndicatorStates.qml"):
            shutil.copy(REPO / "shell/widgets" / name, self.shell / "widgets")
        for name in ("Run.qml", "Command.qml"):
            shutil.copy(REPO / "shell/components" / name, self.shell / "components")
        self.env["QT_QPA_PLATFORM"] = "offscreen"
        self.env["PLUGINS"] = json.dumps({
            p: dict(json.loads((REPO / f"plugins/{p}/plugin.json").read_text()), enabled=True)
            for p in ("screenrecord", "reminders")})

    def click(self, *steps, first=800, **env):
        env = dict(self.env, STEPS=json.dumps(steps), FIRST_CLICK=str(first), **env)
        p = subprocess.run(["qs", "-n", "-c", "fabric"], env=env, stdout=subprocess.PIPE,
                           stderr=subprocess.STDOUT, text=True, timeout=30)
        self.assertEqual(p.returncode, 75, p.stdout)
        line = next(s for s in p.stdout.splitlines() if "RESULT " in s)
        return json.JSONDecoder().raw_decode(line.split("RESULT ", 1)[1])[0]

    def assertShown(self, took):
        # -1: still the old state after 3 s, long before the next 5 s probe.
        self.assertNotIn(-1, took)

    def test_command_that_starts_late(self):
        self.assertShown(self.click(["stay-awake", True], ["stay-awake", False],
                                    ["nightlight", True], ["nightlight", False], UWSM_DELAY="0.5"))

    def test_probe_under_way_at_the_click(self):
        # The first probe has read the processes and is still running when
        # the command ends.
        self.assertShown(self.click(["nightlight", True], first=300, PS_DELAY="1", UWSM_DELAY="0.1"))

    def test_recording_shows_and_stops(self):
        # Detached, as fabric-screenrecord leaves it: no zombie once it ends.
        recorder = subprocess.run(["bash", "-c", "gpu-screen-recorder >/dev/null 2>&1 & echo $!"],
                                  env=self.env, capture_output=True, text=True).stdout
        self.until(lambda: self.running("gpu-screen-recorder"))
        state = self.d / "runtime/fabric-screenrecord"
        state.with_suffix(".pid").write_text(recorder)
        state.with_suffix(".file").write_text(str(self.d / "video.mp4\n"))
        self.assertShown(self.click(["screenrecord.recording", True], ["screenrecord.recording", False],
                                    UWSM_DELAY="0.5"))

    def test_a_plugin_that_is_off_shows_nothing(self):
        (self.stubs / "fabric-reminder").write_text("#!/bin/bash\necho 2\n")
        self.assertShown(self.click(["reminders.reminder", True]))
        plugins = json.loads(self.env["PLUGINS"])
        plugins["reminders"]["enabled"] = False
        self.assertEqual(self.click(["reminders.reminder", True], PLUGINS=json.dumps(plugins)), [-1])

    def test_a_broken_state_command_breaks_no_other(self):
        plugins = json.loads(self.env["PLUGINS"])
        plugins["aa"] = {"enabled": True, "indicators": [{"id": "x", "icon": "x", "state": "exit 3 # )"}]}
        self.assertShown(self.click(["stay-awake", True], ["stay-awake", False], PLUGINS=json.dumps(plugins)))

    def test_lid_awake(self):
        command = self.stubs / "lid"
        command.write_text('#!/bin/bash\ncase $1 in on) touch "$HOME/lid" ;; off) rm "$HOME/lid" ;; '
                           'status) [[ -e $HOME/lid ]] && echo on || echo off ;; esac\n')
        command.chmod(0o700)
        self.assertShown(self.click(["lid-awake", True], ["lid-awake", False], UWSM_DELAY="0.5", LID=str(command)))

    def test_two_bars_share_one_probe(self):
        # The process list is read once per round, however many bars show it.
        ps = self.stubs / "ps"
        ps.write_text(ps.read_text().replace("#!/bin/bash\n", '#!/bin/bash\necho x >>"$HOME/probes"\n'))
        probe = self.shell / "shell.qml"
        probe.write_text(probe.read_text().replace("Indicators { id: bar }", "Indicators { id: bar }\n  Indicators {}"))
        self.click(["dnd", True], first=1500)
        self.assertEqual((self.d / "probes").read_text().count("x"), 1)

    def test_command_outlives_the_shell(self):
        # The shell is gone before the command has even started.
        self.click(["stay-awake", True], LEAVE="1", UWSM_DELAY="1")
        self.assertEqual(self.running("systemd-inhibit"), [])
        self.until(lambda: self.running("systemd-inhibit"))


if __name__ == "__main__":
    unittest.main()
