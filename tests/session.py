"""Session regressions. All commands are doubles, no live session bus or power operations."""
import importlib.util
import os
from pathlib import Path
import subprocess
import tempfile
import time
import unittest
from unittest import mock

BIN = Path("bin").absolute()


class Session(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d = Path(tmp.name)
        (self.d/"proc").mkdir()
        (self.d/"plugins").mkdir()
        (self.d/"plugin-index.json").write_text("{}\n")
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name,
                        XDG_CONFIG_HOME=str(self.d/".config"),
                        XDG_STATE_HOME=str(self.d/".local/state"),
                        XDG_CACHE_HOME=str(self.d/".cache"),
                        XDG_DATA_HOME=str(self.d/".local/share"),
                        WAYLAND_DISPLAY="test", PATH=f"{tmp.name}:{BIN}:/usr/bin",
                        FABRIC_SH=str(Path("share/sh").absolute()),
                        FABRIC_PLUGIN_SYSTEM=str(self.d/"plugins"),
                        FABRIC_PLUGIN_INDEX=str(self.d/"plugin-index.json"),
                        FABRIC_PROC_ROOT=str(self.d/"proc"))
        self.fake("qs", """
case "$TEST" in
  timeout) exec sleep 10 ;;
  missing) echo 'No running instances' >&2; exit 255 ;;
  empty) exit 0 ;;
  malformed) echo 'Function not found.' ;;
  error) exit 7 ;;
  *) echo "$TEST" ;;
esac""")
        for cmd in ("systemctl", "busctl", "pgrep", "pkill", "uwsm", "loginctl"):
            self.fake(cmd, "exit 1")

    def fake(self, name, body):
        path = self.d/name
        path.write_text('#!/bin/bash\necho "' + name + ' $*" >>"$HOME/calls"\n' + body + '\n')
        path.chmod(0o700)

    def result(self, *args, test="", env=None, timeout=20):
        return subprocess.run(args, env=dict(self.env if env is None else env, TEST=test),
                              text=True, capture_output=True, timeout=timeout)

    def invoke(self, *args, test="", status=0, env=None, timeout=20):
        p = self.result(*args, test=test, env=env, timeout=timeout)
        self.assertEqual(p.returncode, status, (args, p.stderr))
        return p.stdout.strip()

    def process(self, pid, name, marker="PRIVATE_PROCESS_ARG"):
        proc = self.d/"proc"/str(pid)
        proc.mkdir()
        (proc/"comm").write_text(name + "\n")
        (proc/"cgroup").write_text("0::/user.slice/fabric-shell.service\n")
        (proc/"cmdline").write_bytes(name.encode() + b"\0monitor\0" + marker.encode() + b"\0")

    def doctor_fixture(self):
        self.fake("systemctl", 'printf "ActiveState=active\\nMainPID=17\\nNRestarts=2\\n"')
        self.fake("qs", "echo unlocked")
        (self.d/"fabric-sleep-ready").write_text("17")

    def test_compositor(self):
        self.fake("hyprctl", 'if [[ $TEST == hung ]]; then exec sleep 15; fi; echo "$*"')
        self.assertEqual(self.invoke("fabric-hyprctl", "monitors", "-j"), "monitors -j")
        self.invoke("fabric-hyprctl", "monitors", test="hung", status=124)
        self.invoke("fabric-brightness", "--monitor", status=2)

    def test_ipc(self):
        for value, code in (("secure", 0), ("timeout", 124), ("empty", 65), ("missing", 69),
                            ("malformed", 66), ("error", 1), ("false", 66), ("junk\nsecure", 66)):
            self.invoke("fabric-ipc", "lock", "state", test=value, status=code)
        self.invoke("fabric-ipc", "menu", "toggle", test="empty")
        self.invoke("fabric-ipc", "menu", "toggle", test="malformed", status=66)
        self.invoke("fabric-ipc", "menu", "toggle", test="Not ready to accept queries yet.", status=66)

    def test_ipc_usage_and_unavailable(self):
        self.invoke("fabric-ipc", status=2)
        self.invoke("fabric-ipc", "lock", status=2)
        empty = self.d/"empty-path"
        empty.mkdir()
        self.invoke(str(BIN/"fabric-ipc"), "lock", "state",
                    env=dict(self.env, PATH=str(empty)), status=127)

    def test_ipc_multiline_and_state_replies(self):
        self.fake("qs", 'printf "%s" "$TEST"')
        self.assertEqual(self.invoke("fabric-ipc", "menu", "toggle", test="first\nsecond"),
                         "first\nsecond")
        self.invoke("fabric-ipc", "menu", "toggle", test="")
        for value in ("warning\nError: PRIVATE_IPC", "warning\nNot ready to accept queries yet.",
                      "warning\nInvalid arguments"):
            self.invoke("fabric-ipc", "menu", "toggle", test=value, status=66)
        for target in (("lock", "isLocked"), ("notifications", "dndOn")):
            for value in ("true", "false"):
                self.assertEqual(self.invoke("fabric-ipc", *target, test=value), value)
            self.invoke("fabric-ipc", *target, test="", status=65)
            self.invoke("fabric-ipc", *target, test="junk", status=66)

    def test_fab_ipc_propagates_errors_and_last_line(self):
        script = '. "$FABRIC_SH/fabric.sh"; fab_ipc lock state'
        for value, code in (("secure", 0), ("empty", 65), ("malformed", 66),
                            ("missing", 69), ("error", 1), ("timeout", 124)):
            self.invoke("/bin/bash", "-c", script, test=value, status=code)
        self.fake("qs", "printf 'first\\nsecond\\n'")
        self.assertEqual(self.invoke("/bin/bash", "-c",
                                     '. "$FABRIC_SH/fabric.sh"; fab_ipc menu toggle'), "second")
        empty = self.d/"empty-path"
        empty.mkdir()
        self.invoke("/bin/bash", "-c", script, env=dict(self.env, PATH=str(empty)), status=127)

    def test_timeout_classes_and_hanging_process(self):
        spec = importlib.util.spec_from_file_location("fabric_session_under_test",
                                                      Path("share/python/fabric_session.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        with mock.patch.object(module, "run", return_value="") as run:
            for args, expected in ((("osd", "level", "volume", "1"), .6),
                                   (("media", "playPause"), .6),
                                   (("clock", "resync"), .6),
                                   (("menu", "toggle"), 2),
                                   (("notifications", "toggleDnd"), 2)):
                module.ipc(*args)
                self.assertEqual(run.call_args.kwargs["timeout"], expected)
        self.fake("qs", "exec sleep 10")
        start = time.monotonic()
        self.invoke("fabric-ipc", "osd", "level", "volume", "1", status=124)
        self.assertLess(time.monotonic() - start, 4)
        start = time.monotonic()
        self.invoke("fabric-ipc", "menu", "toggle", status=124)
        self.assertLess(time.monotonic() - start, 6)

    def test_key_callers_do_not_wait_for_ipc(self):
        self.fake("wpctl", "exit 0")
        self.fake("qs", "exec sleep 10")
        start = time.monotonic()
        self.invoke("fabric-volume", "up")
        self.assertLess(time.monotonic() - start, 4)
        self.fake("hyprctl", 'echo \'[{"name":"eDP-1","focused":true}]\'')
        self.fake("brightnessctl", 'if [[ $1 == -m ]]; then echo "backlight,0,100,50%"; fi; exit 0')
        start = time.monotonic()
        self.invoke("fabric-brightness", "up")
        self.assertLess(time.monotonic() - start, 4)
        calls = (self.d/"calls").read_text()
        self.assertIn("osd level volume", calls)
        self.assertIn("osd level brightness", calls)

    def test_clock_resync_unit(self):
        self.invoke("fabric-ipc", "clock", "resync", test="empty")
        self.invoke("fabric-ipc", "clock", "resync", test="missing", status=69)
        self.invoke("fabric-ipc", "clock", "resync", test="malformed", status=66)
        unit = Path("system/systemd-user/fabric-clock-resync.service").read_text()
        self.assertIn("TimeoutStartSec=3s", unit)
        self.assertIn("SuccessExitStatus=69", unit)
        self.assertIn("ExecStart=/usr/bin/fabric-ipc clock resync", unit)

    def power(self):
        (self.d/"fabric-sleep-ready").write_text("17")
        self.fake("systemctl", """
case "$*" in
  *MainPID*) echo 17 ;;
  *suspend|*hibernate) touch "$HOME/slept" ;;
  *) exit 1 ;;
esac""")
        self.fake("qs", """
case "$*" in
  *prepareSleep) echo requested ;;
  *"wait lock confirmed") sleep .03 ;;
  *"lock state") echo "$TEST" ;;
  *"lock held") echo secure ;;
  *) exit 1 ;;
esac""")

    def test_suspend(self):
        self.power()
        for state in ("unknown", "requested", "unlocked", "failed"):
            self.invoke("fabric-sleep", "suspend", test=state, status=75)
            self.assertFalse((self.d/"slept").exists())
        for action in ("suspend", "hibernate"):
            self.invoke("fabric-sleep", action, test="secure")
            (self.d/"slept").unlink()
        (self.d/"fabric-sleep-ready").write_text("18")
        self.invoke("fabric-sleep", "suspend", test="secure", status=75)
        self.assertFalse((self.d/"slept").exists())

    def test_sleep_races(self):
        self.power()
        for fault in ("echo unknown", 'echo 0 > "$HOME/fabric-sleep-ready"; echo secure'):
            self.fake("qs", 'case "$*" in *"lock state") echo secure ;; *held) echo unknown ;; *) '+fault+' ;; esac')
            self.invoke("fabric-sleep", "suspend", status=75)
            self.assertFalse((self.d/"slept").exists())
        self.fake("qs", 'case "$*" in *held) echo unknown ;; *) echo secure ;; esac')
        (self.d/"fabric-sleep-ready").write_text("17")
        self.invoke("fabric-sleep", "suspend", status=75)
        self.assertFalse((self.d/"slept").exists())

    def manager(self):
        self.fake("systemctl", """
case "$*" in
  *show-environment) echo WAYLAND_DISPLAY=test; echo HYPRLAND_INSTANCE_SIGNATURE=fixture ;;
  *MainPID*) if [[ -e "$HOME/restarted" ]]; then echo 23; else cat "$HOME/pid"; fi ;;
  *is-active*) exit 0 ;;
  *start*) touch "$HOME/restarted" ;;
  *) exit 1 ;;
esac""")
        (self.d/"pid").write_text("17")
        self.fake("busctl", 'echo "b false"')
        self.fake("qs", """
case "$*" in
  *"state")
    case "$TEST" in
      absent) echo 'No running instances' >&2; exit 255 ;;
      hung) exec sleep 15 ;;
      *) echo "$TEST" ;;
    esac ;;
  *"restart 17") touch "$HOME/restarted"; echo accepted ;;
  *"health 23") echo ready ;;
  *) exit 1 ;;
esac""")
        return self.d/".local/state/fabric/shell-restart"

    def test_deferred(self):
        marker = self.manager()
        for state, code in (("secure", 75), ("requested", 75), ("unknown", 75),
                            ("failed", 75), ("hung", 124), ("bad", 66), ("", 65)):
            self.invoke("fabric-shell-restart", test=state, status=code)
            self.assertTrue(marker.exists())
            self.assertFalse((self.d/"restarted").exists())
        self.assertNotIn("pkill", (self.d/"calls").read_text())
        self.fake("busctl", 'echo "b true"')
        self.invoke("fabric-shell-restart", "--pending", test="unlocked", status=75)
        self.assertTrue(marker.exists())
        self.fake("busctl", 'echo "b false"')
        self.invoke("fabric-shell-restart", "--pending", test="unlocked")
        self.assertFalse(marker.exists())
        self.assertIn("lock health 23", (self.d/"calls").read_text())

    def test_recovery_marker(self):
        self.env["HYPRLAND_INSTANCE_SIGNATURE"] = "mock"
        self.fake("qs", 'echo "${FABRIC_RECOVER_LOCK:-0}"')
        helper = "libexec/fabric-shell-session"
        for code, result in (("75","0"), ("0","1"), ("1","1")):
            self.env.update(SERVICE_RESULT="success", EXIT_CODE="exited", EXIT_STATUS=code)
            self.invoke(helper, "stopped")
            self.assertEqual(self.invoke(helper), result)
            self.assertEqual(self.invoke(helper), "0")

    def test_absence_and_parallel(self):
        import fcntl
        marker = self.manager()
        with (self.d/"fabric-restart.lock").open("a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            self.invoke("fabric-shell-restart", test="unlocked", status=75)
            self.assertTrue(marker.exists())
        (self.d/"pid").write_text("0")
        self.invoke("fabric-shell-restart", "--if-running", test="absent")
        self.assertFalse((self.d/"restarted").exists())
        self.invoke("fabric-shell-restart", test="absent")
        self.assertTrue((self.d/"restarted").exists())

    def test_private_diagnostics(self):
        self.doctor_fixture()
        self.process(123, "nmcli")
        self.fake("journalctl", "echo PRIVATE_JOURNAL; exit 1")
        result = self.result("fabric-doctor", "--session")
        self.assertEqual(result.returncode, 0, result.stderr)
        output = result.stdout + result.stderr
        for marker in ("PRIVATE_PROCESS_ARG", "PRIVATE_JOURNAL"):
            self.assertNotIn(marker, output)
        for metadata in ("fabric-shell PID 17, restarts 2", "fabric-lock-on-sleep PID 17, restarts 2",
                         "lock unlocked", "nmcli monitors 1", "gdbus monitors 0"):
            self.assertIn(metadata, result.stdout)
        self.assertNotIn("journalctl", (self.d/"calls").read_text())
        self.assertFalse((self.d/".local/state").exists())

        cfg = self.d/".config/fabric"
        cfg.mkdir(parents=True)
        (cfg/"commands.json").write_text("PRIVATE_CONFIG")
        result = self.result("fabric-doctor", "--session")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("PRIVATE_CONFIG", result.stdout + result.stderr)
        self.assertIn("commands.json", result.stderr)
        (cfg/"commands.json").unlink()

        self.fake("qs", 'printf "PRIVATE_IPC_RAW\\n"')
        result = self.result("fabric-doctor", "--session")
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("PRIVATE_IPC_RAW", result.stdout + result.stderr)
        self.assertIn("IPC status 66", result.stderr)

    def test_diagnosis_timeout_and_corruption(self):
        self.doctor_fixture()
        self.fake("systemctl", "echo PRIVATE_SYSTEMCTL; exec sleep 10")
        self.fake("qs", "echo PRIVATE_TIMEOUT; exec sleep 10")
        start = time.monotonic()
        result = self.result("fabric-doctor", "--session", timeout=25)
        self.assertEqual(result.returncode, 1)
        self.assertLess(time.monotonic() - start, 15)
        self.assertIn("IPC status 124", result.stderr)
        self.assertNotIn("PRIVATE_SYSTEMCTL", result.stdout + result.stderr)
        self.assertNotIn("PRIVATE_TIMEOUT", result.stdout + result.stderr)

        self.doctor_fixture()
        self.fake("systemctl", 'printf "MainPID=PRIVATE_PID\\nNRestarts=PRIVATE_RESTARTS\\nActiveState=active\\n"')
        self.fake("qs", 'printf "\\377"')
        result = self.result("fabric-doctor", "--session")
        self.assertNotEqual(result.returncode, 0)
        output = result.stdout + result.stderr
        for marker in ("PRIVATE_PID", "PRIVATE_RESTARTS", "Traceback"):
            self.assertNotIn(marker, output)
        self.assertIn("IPC status 66", result.stderr)

    def test_recovery_failure(self):
        marker = self.manager()
        self.fake("qs", """
case "$*" in
  *state) echo unlocked ;;
  *restart*) touch "$HOME/restarted"; echo accepted ;;
  *health*) echo unknown ;;
esac""")
        self.invoke("fabric-shell-restart", test="unlocked", status=124)
        self.assertTrue(marker.exists())


if __name__ == "__main__":
    unittest.main()
