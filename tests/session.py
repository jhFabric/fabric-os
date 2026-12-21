"""Session regressions. All commands are doubles, no live session bus or power operations."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

BIN = Path("bin").absolute()


class Session(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d = Path(tmp.name)
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, WAYLAND_DISPLAY="test",
                        PATH=f"{tmp.name}:{BIN}:/usr/bin", FABRIC_SH=str(Path("share/sh").absolute()))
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

    def invoke(self, *args, test="", status=0):
        p = subprocess.run(args, env=dict(self.env, TEST=test), text=True, capture_output=True, timeout=9)
        self.assertEqual(p.returncode, status, (args, p.stderr))
        return p.stdout.strip()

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
        self.fake("systemctl", 'printf "ActiveState=active\\nMainPID=17\\nNRestarts=2\\n"')
        (self.d/"fabric-sleep-ready").write_text("17")
        self.env["FABRIC_SH"] = str(Path("share/sh").absolute())
        self.env["FABRIC_PLUGIN_SYSTEM"] = str(self.d/"plugins")
        self.invoke("fabric-doctor", "--session", test="unlocked")
        cfg = self.d/".config/fabric"
        cfg.mkdir(parents=True)
        (cfg/"commands.json").write_text("PRIVATE_CANARY")
        result = subprocess.run(["fabric-doctor", "--session"], env=dict(self.env, TEST="PRIVATE_CANARY"),
                                capture_output=True, text=True, timeout=5)
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn("PRIVATE_CANARY", result.stdout + result.stderr)
        self.assertIn("commands.json", result.stderr)
        self.assertFalse((self.d/".local/state").exists())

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
