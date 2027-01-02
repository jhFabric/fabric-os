"""Session regressions. All commands are doubles, no live session bus or power operations."""
import importlib.util
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import time
import unittest
import warnings
from unittest import mock

sys.path.insert(0, str(Path("share/python").absolute()))
import fabric_session

BIN = Path("bin").absolute()


def command(name):
    """The globals of a session command, loaded without running it."""
    names = dict(__file__=str(BIN/name), __name__=name)
    with mock.patch.object(fabric_session, "main"):
        exec(compile((BIN/name).read_text(), name, "exec"), names)
    return names


class Clock:
    """Deadlines pass without waiting."""
    def __init__(self):
        self.now = 0

    def monotonic(self):
        return self.now

    def sleep(self, seconds):
        self.now += seconds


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

    def test_health_replies(self):
        self.fake("qs", 'printf "%s" "$TEST"')
        for value, code in (("ready", 0), ("unknown", 0), ("", 65), ("junk", 66),
                            ("ready\njunk", 66), ("junk\nready", 66), ("ready ", 66)):
            self.invoke("fabric-ipc", "lock", "health", "23", test=value, status=code)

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

    def test_notifications_and_ddc_are_bounded(self):
        # The double shortens the caller's own limit, an unbounded call would hang.
        self.fake("timeout", '[[ $1 == -k ]] || exit 99; shift 3; exec /usr/bin/timeout -k 1 1 "$@"')
        self.fake("notify-send", "exec sleep 30")
        self.fake("hyprctl", """echo '[{"name":"DP-1","focused":true}]'""")
        self.invoke("/bin/bash", "-c", '. "$FABRIC_SH/fabric.sh"; fab_notify title body', timeout=6)
        self.invoke("fabric-media-note", "", "title", "artist", status=124, timeout=6)
        # A hung detection must not leave a cache without the monitor's bus.
        self.fake("ddcutil", "exec sleep 30")
        self.invoke("fabric-brightness", "up", status=1, timeout=6)
        self.assertFalse((self.d/"fabric-ddc-buses").exists())
        (self.d/"fabric-ddc-buses").write_text("DP-1 4\n")
        for args in (("get",), ("set", "40"), ("up",)):
            self.invoke("fabric-brightness", *args, status=1, timeout=6)
        # The lock is free again, so the next key press works.
        self.fake("ddcutil", '[[ $* == *getvcp* ]] && echo "VCP 10 C 50 100"; exit 0')
        self.fake("qs", "exit 0")
        self.invoke("fabric-brightness", "up")
        self.assertIn("setvcp 10 55", (self.d/"calls").read_text())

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

    def test_sleep_contention(self):
        import fcntl
        self.power()
        with (self.d/"fabric-sleep.lock").open("a") as f:
            fcntl.flock(f, fcntl.LOCK_EX)
            p = self.result("fabric-sleep", "suspend", test="secure")
        self.assertEqual(p.returncode, 75, p.stderr)
        self.assertNotIn("errno", p.stderr)
        self.assertFalse((self.d/"slept").exists())
        self.assertFalse((self.d/"calls").exists())

    def test_parallel_sleep_submits_once(self):
        self.power()
        os.mkfifo(self.d/"gate")
        self.fake("systemctl", """
case "$*" in
  *MainPID*) echo 17 ;;
  *suspend|*hibernate) echo x >>"$HOME/slept"; read -r <"$HOME/gate" ;;
esac""")
        first = subprocess.Popen(["fabric-sleep", "suspend"], env=dict(self.env, TEST="secure"))
        try:
            self.until(lambda: (self.d/"slept").exists())
            for action in ("suspend", "hibernate"):
                self.invoke("fabric-sleep", action, test="secure", status=75)
            with (self.d/"gate").open("w") as gate:
                gate.write("\n")
            self.assertEqual(first.wait(10), 0)
        finally:
            if first.poll() is None:
                first.kill()
                first.wait()
        self.assertEqual((self.d/"slept").read_text(), "x\n")

    def test_sleep_watcher_loss(self):
        self.power()
        (self.d/"fabric-sleep-ready").unlink()
        self.invoke("fabric-sleep", "suspend", test="secure", status=75)
        # Another watcher took over while the lock was being confirmed.
        (self.d/"fabric-sleep-ready").write_text("17")
        self.fake("systemctl", """
case "$*" in
  *MainPID*) [[ ! -e $HOME/asked ]] || { echo 18; exit; }; touch "$HOME/asked"; echo 17 ;;
  *) touch "$HOME/slept" ;;
esac""")
        self.invoke("fabric-sleep", "suspend", test="secure", status=75)
        # The marker vanished instead: the watcher began a transition.
        self.power()
        self.fake("qs", 'rm -f "$HOME/fabric-sleep-ready"; echo secure')
        self.invoke("fabric-sleep", "suspend", test="secure", status=75)
        self.assertFalse((self.d/"slept").exists())

    def test_sleep_ipc_loss_and_refused_request(self):
        for lost in ("prepareSleep", "lock state", "lock held"):
            self.power()
            body = (self.d/"qs").read_text().split("\n", 2)[2]
            self.fake("qs", f"if [[ $* == *'{lost}' ]]; then echo 'No running instances' >&2; exit 255; fi\n" + body)
            self.invoke("fabric-sleep", "suspend", test="secure", status=69)
            self.assertFalse((self.d/"slept").exists(), lost)
        self.power()
        self.fake("systemctl", 'case "$*" in *MainPID*) echo 17 ;; *) echo PRIVATE_REFUSAL >&2; exit 1 ;; esac')
        p = self.result("fabric-sleep", "hibernate", test="secure")
        self.assertEqual(p.returncode, 1)
        self.assertNotIn("PRIVATE_REFUSAL", p.stdout + p.stderr)

    def test_sleep_replaces_only_a_silent_shell(self):
        self.power()
        for code, replaced in ((124, 1), (75, 0), (69, 0)):
            names = command("fabric-sleep")
            (self.d/"slept").unlink(missing_ok=True)
            (self.d/"fabric-sleep-ready").write_text("17")
            with mock.patch.dict(os.environ, self.env), \
                    mock.patch.dict(names, confirmed_lock=mock.Mock(side_effect=fabric_session.Failure("x", code)),
                                    replaced_shell_lock=mock.Mock(), ipc=lambda *a: "secure"):
                if replaced:
                    names["sleep"]("suspend")
                else:
                    self.assertRaises(fabric_session.Failure, names["sleep"], "suspend")
                self.assertEqual(names["replaced_shell_lock"].call_count, replaced, code)
            self.assertEqual((self.d/"slept").exists(), bool(replaced), code)

    def test_a_replaced_shell_must_confirm(self):
        late = [fabric_session.Failure("starting", 69)] * 3
        for answers, budget, ok in ((late + [None], 15, True), (late * 9, 2, False)):
            with mock.patch.object(fabric_session, "time", Clock()), \
                    mock.patch.object(fabric_session, "request_lock") as request, \
                    mock.patch.object(fabric_session, "confirmed_lock", side_effect=answers + late * 9):
                if ok:
                    fabric_session.replaced_shell_lock(budget)
                else:
                    self.assertRaises(fabric_session.Failure, fabric_session.replaced_shell_lock, budget)
                request.assert_called_once_with()

    def confirmation(self, at, sleep=False, budget=4, stall=0):
        """confirmed_lock against a compositor that confirms at a virtual time.

        Like the real signal, `wait` only sees a confirmation that comes after
        it has subscribed."""
        clock = Clock()
        calls = []

        def state():
            return "secure" if at is not None and clock.now >= at else "requested"

        def ipc(target, function, timeout=None):
            calls.append(function)
            if stall and function == "state" and len(calls) == 2:
                clock.now += timeout
                raise fabric_session.Failure("timeout", 124)
            answer = state()
            clock.now += .02    # the answer is on its way while the compositor goes on
            return answer

        def run(*args, timeout=2):
            calls.append("wait")
            if at is not None and clock.now < at <= clock.now + timeout:
                clock.now = at
                return ""
            clock.now += timeout
            raise fabric_session.Failure("timeout", 124)

        with mock.patch.multiple(fabric_session, ipc=ipc, run=run, time=clock):
            try:
                fabric_session.confirmed_lock(sleep=sleep, budget=budget)
            except fabric_session.Failure as e:
                return e.code, clock.now, calls
        return 0, clock.now, calls

    def test_confirmation_between_query_and_wait(self):
        for sleep, budget in ((False, 4), (True, 6)):
            # at .01: after the first answer was taken, before anything else runs
            for at in (0, .01, .15, 2):
                code, took, _ = self.confirmation(at, sleep, budget)
                self.assertEqual(code, 0, at)
                self.assertLess(took, at + .2, (sleep, at))
            code, took, calls = self.confirmation(None, sleep, budget)
            self.assertEqual(code, 75)
            self.assertLessEqual(took, budget)
            self.assertGreater(took, budget - 1)
            self.assertLess(len(calls), budget / .05)    # paced, not a busy loop

    def test_confirmation_survives_an_unanswered_query(self):
        code, took, _ = self.confirmation(.3, stall=1)
        self.assertEqual(code, 0)
        self.assertLess(took, 1)

    def until(self, predicate):
        deadline = time.monotonic() + 10
        while not predicate():
            self.assertLess(time.monotonic(), deadline)
            time.sleep(.01)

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

    def restarted(self, health, pids=("17", "17", "23")):
        """Run a restart in process. Returns its failure code and whether the request was kept."""
        names = command("fabric-shell-restart")
        names["time"] = Clock()
        self.asked = []
        sequence = list(pids)

        def run(*args, timeout=2):
            if "show-environment" in args:
                return "WAYLAND_DISPLAY=test\nHYPRLAND_INSTANCE_SIGNATURE=fixture"
            if "MainPID" in args:
                pid = sequence.pop(0) if len(sequence) > 1 else sequence[0]
                if pid == "error":
                    raise fabric_session.Failure("timeout", 124)
                return pid
            if args[0] == "busctl":
                return "b false"
            if "is-active" in args:
                return "active"
            if args[-2:-1] == ("health",):
                self.asked.append(args[-1])
                return health(args[-1])
            if args[-2:-1] == ("restart",):
                self.asked.append("restart " + args[-1])
                return "accepted"
            if args[-2:] == ("lock", "state"):
                return "unlocked"
            raise AssertionError(args)

        names["run"] = run
        code = 0
        with mock.patch.object(fabric_session, "run", run), mock.patch.dict(os.environ, self.env, clear=True), \
                warnings.catch_warnings():
            # The process usually ends here and closes its lock file.
            warnings.simplefilter("ignore", ResourceWarning)
            try:
                names["restart"]()
            except fabric_session.Failure as e:
                code = e.code
        return code, (self.d/".local/state/fabric/shell-restart").exists()

    def test_only_a_healthy_successor_completes_a_restart(self):
        self.assertEqual(self.restarted(lambda pid: "ready"), (0, False))
        self.assertEqual(self.asked, ["restart 17", "23"])
        for reply in ("", "junk", "unknown", "ready\njunk"):
            self.assertEqual(self.restarted(lambda pid: reply), (124, True), reply)
        # The old process never confirms itself, even while it still answers.
        self.assertEqual(self.restarted(lambda pid: "ready", pids=("17",)), (124, True))
        self.assertEqual(self.asked, ["restart 17"])

    def test_restart_follows_a_changing_main_pid(self):
        pids = ("17", "17", "0", "23", "error", "24")
        self.assertEqual(self.restarted(lambda pid: "ready" if pid == "24" else "unknown", pids), (0, False))
        self.assertEqual(self.asked, ["restart 17", "23", "24"])

    def test_request_during_completion_is_kept(self):
        marker = self.d/".local/state/fabric/shell-restart"
        unlink, replace = Path.unlink, os.replace

        def request():
            if marker.exists():
                os.utime(marker, ns=(1, 1))
            else:
                marker.touch()

        def late_unlink(path, *args, **kwargs):
            request()
            unlink(path, *args, **kwargs)

        def late_replace(*args):
            request()
            replace(*args)

        with mock.patch.object(Path, "unlink", late_unlink), mock.patch.object(os, "replace", late_replace):
            self.assertEqual(self.restarted(lambda pid: "ready"), (0, True))
        self.assertEqual([p.name for p in marker.parent.iterdir()], ["shell-restart"])

    def test_parallel_restart_keeps_the_second_request(self):
        marker = self.manager()
        body = (self.d/"qs").read_text().split("\n", 2)[2]
        self.fake("qs", 'if [[ $* == *health* && ! -e $HOME/release ]]; then exit 1; fi\n' + body)
        first = subprocess.Popen(["fabric-shell-restart"], env=dict(self.env, TEST="unlocked"))
        try:
            self.until(lambda: (self.d/"calls").exists() and "health 23" in (self.d/"calls").read_text())
            self.invoke("fabric-shell-restart", test="unlocked", status=75)
            (self.d/"release").touch()
            self.assertEqual(first.wait(15), 0)
        finally:
            if first.poll() is None:
                first.kill()
                first.wait()
        self.assertTrue(marker.exists())
        self.assertEqual((self.d/"calls").read_text().count("lock restart 17"), 1)

    def test_recovery_marker(self):
        self.env["HYPRLAND_INSTANCE_SIGNATURE"] = "mock"
        self.fake("qs", 'echo "${FABRIC_RECOVER_LOCK:-0}"')
        helper = "libexec/fabric-shell-session"
        for code, result in (("75","0"), ("0","1"), ("1","1")):
            self.env.update(SERVICE_RESULT="success", EXIT_CODE="exited", EXIT_STATUS=code)
            self.invoke(helper, "stopped")
            self.assertEqual(self.invoke(helper), result)
            self.assertEqual(self.invoke(helper), "0")
        self.env.update(SERVICE_RESULT="signal", EXIT_CODE="killed", EXIT_STATUS="SEGV")
        self.invoke(helper, "stopped")
        self.assertEqual(self.invoke(helper), "1")
        # Quickshell would restart itself in the same process: no exit for
        # systemd to see, no marker and no lock after a crash.
        self.fake("qs", 'echo "$QS_DISABLE_CRASH_HANDLER"')
        self.assertEqual(self.invoke(helper), "1")

    def test_no_core_dump_of_a_shell_with_a_password(self):
        import json
        import re
        unit = Path("system/systemd-user/fabric-shell.service").read_text()
        self.assertIn("\nLimitCORE=0:infinity\n", unit)
        # uwsm-app waits a second for its helper when that is not running yet.
        self.assertIn("\nWants=wayland-wm-app-daemon.service\n", unit)
        # The greeter: neither a core nor Quickshell's own handler and its files.
        (self.d/"fabric-greeter").mkdir()
        self.fake("hyprctl", "exit 0")
        self.fake("qs", 'echo "$(ulimit -Sc) $(ulimit -Hc) $QS_DISABLE_CRASH_HANDLER"')
        self.invoke("bash", "-c", "ulimit -Sc hard; exec libexec/fabric-greeter --shell")
        self.assertEqual((self.d/"fabric-greeter/greeter.log").read_text(), "0 0 1\n")
        # A program started from the shell gets its soft limit back, whatever
        # the hard one is, and its arguments unchanged.
        self.fake("uwsm-app", 'echo "$(ulimit -Sc)"; printf "<%s>" "$@"')
        source = re.search(r"property var unit: (\[.*'ulimit.*\])", Path("shell/components/Run.qml").read_text())
        argv = json.loads(re.sub(r"'(.*)'", lambda m: json.dumps(m[1]), source[1]))
        import resource
        hard = resource.getrlimit(resource.RLIMIT_CORE)[1]
        for limit in {0, hard}:
            p = subprocess.run([*argv, "a b", "$HOME", ""], env=self.env, text=True, capture_output=True,
                               preexec_fn=lambda: resource.setrlimit(resource.RLIMIT_CORE, (0, limit)))
            word = "unlimited" if limit == resource.RLIM_INFINITY else str(limit // 1024)
            self.assertEqual(p.stdout, word + "\n<--><a b><$HOME><>", p.stderr)
        # No program is started past Run.app.
        direct = [f"{p}:{line.strip()}" for d in ("shell", "plugins") for p in Path(d).rglob("*.qml")
                  for line in p.read_text().splitlines() if '"uwsm"' in line]
        self.assertEqual(len(direct), 1, direct)
        self.assertIn("fabric-shell-restart", direct[0])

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

    def lock_fixture(self):
        """A shell of one word: absent, exiting, hung, or the lock's state."""
        self.env["HYPRLAND_INSTANCE_SIGNATURE"] = "mock"
        self.fake("qs", """
if [[ $1 == -n ]]; then echo "${FABRIC_RECOVER_LOCK:-0}"; exit; fi
case "$(cat "$HOME/shell")" in
  absent) echo 'No running instances' >&2; exit 255 ;;
  hung) exec sleep 15 ;;
  exiting) echo unknown ;;
  private) echo PRIVATE_REPLY; echo PRIVATE_ERROR >&2 ;;
  old) case "$*" in *request) echo 'Function not found.' ;; *isLocked) echo true ;; esac ;;
  *) echo requested ;;
esac""")
        self.shell("absent")

    def shell(self, state):
        (self.d/"next").write_text(state)
        os.replace(self.d/"next", self.d/"shell")

    def requests(self, instance="mock"):
        return sorted(p.name for p in self.d.glob(f"fabric-recover-{instance}*"))

    def test_lock_request_survives_a_missing_shell(self):
        self.lock_fixture()
        for state in ("absent", "hung", "exiting", "private"):
            self.shell(state)
            if state in ("absent", "hung"):
                start = time.monotonic()
                p = self.result("fabric-ipc", "lock", "lock")
                self.assertEqual((p.returncode, p.stdout), (75, ""), state)
                self.assertLess(time.monotonic() - start, 12)
            else:
                code, message = self.refused()
                self.assertEqual(code, 75, state)
                self.assertNotIn("PRIVATE", message)
            self.assertEqual(len(self.requests()), 1, state)
            # The next start takes the request over, however late it comes.
            self.assertEqual(self.invoke("libexec/fabric-shell-session"), "1")
            self.assertEqual(self.requests(), [])
            self.assertEqual(self.invoke("libexec/fabric-shell-session"), "0")

    def refused(self, **env):
        """An unanswered request whose deadline passes without waiting."""
        with mock.patch.object(fabric_session, "time", Clock()), \
                mock.patch.dict(os.environ, dict(self.env, **env), clear=True), \
                self.assertRaises(fabric_session.Failure) as raised:
            fabric_session.request_lock()
        return raised.exception.code, str(raised.exception)

    def test_lock_request_reaches_a_shell(self):
        self.lock_fixture()
        for state in ("unlocked", "old"):
            self.shell(state)
            self.assertEqual(self.invoke("fabric-ipc", "lock", "lock"), "")
            self.assertEqual(self.requests(), [])
        # An accepted request is no proof of coverage.
        self.shell("unlocked")
        self.fake("qs", 'case "$*" in *wait*) exec sleep .05 ;; *) echo requested ;; esac')
        self.invoke("fabric-ipc", "lock", "cover", status=75)

    def test_parallel_lock_requests(self):
        self.lock_fixture()
        callers = [subprocess.Popen(["fabric-ipc", "lock", "lock"], env=self.env, stderr=subprocess.DEVNULL)
                   for _ in range(5)]
        try:
            self.until(lambda: len(self.requests()) == 5)
            # One more arrives while the start script clears what it has read.
            self.fake("rm", ': >"$HOME/fabric-recover-mock.late"; exec /usr/bin/rm "$@"')
            self.assertEqual(self.invoke("libexec/fabric-shell-session"), "1")
            self.assertEqual(self.requests(), ["fabric-recover-mock.late"])
            self.shell("unlocked")
            self.assertEqual([p.wait(10) for p in callers], [0] * 5)
        finally:
            for p in callers:
                if p.poll() is None:
                    p.kill()
                    p.wait()
        # Accepted requests clear their own files only.
        self.assertEqual(self.requests(), ["fabric-recover-mock.late"])
        self.invoke("libexec/fabric-shell-session", "started", env=dict(self.env, MAINPID=str(os.getpid())))
        self.assertEqual(self.requests(), [])

    def test_lock_request_belongs_to_its_session(self):
        self.lock_fixture()
        foreign = ["fabric-recover-mock2", "fabric-recover-mock2.a", "fabric-recover-other.b"]
        for name in foreign:
            (self.d/name).touch()
        self.assertEqual(self.invoke("libexec/fabric-shell-session"), "0")
        self.shell("unlocked")
        self.invoke("libexec/fabric-shell-session", "started", env=dict(self.env, MAINPID=str(os.getpid())))
        self.assertFalse((self.d/"calls").read_text().count("lock request"))
        self.assertEqual(sorted(p.name for p in self.d.glob("fabric-recover-*")), foreign)
        # Outside a session, or with an odd instance, nothing is stored and
        # nothing is claimed.
        self.shell("absent")
        for instance in ("", "../mock"):
            self.assertEqual(self.refused(HYPRLAND_INSTANCE_SIGNATURE=instance), (69, "shell unavailable"))
        self.assertEqual(sorted(p.name for p in self.d.glob("fabric-recover-*")), foreign)

    def test_unusable_lock_request_storage(self):
        self.lock_fixture()
        env = dict(self.env, XDG_RUNTIME_DIR=str(self.d/"nowhere"))
        self.assertEqual(self.refused(**env), (69, "shell unavailable"))
        self.shell("unlocked")
        self.invoke("fabric-ipc", "lock", "lock", env=env)
        # A marker that cannot be removed locks again but never stops the shell.
        (self.d/"fabric-recover-mock.a").touch()
        self.fake("rm", "exit 1")
        self.assertEqual(self.invoke("libexec/fabric-shell-session"), "1")
        self.assertEqual(self.requests(), ["fabric-recover-mock.a"])

    def test_adoption_ends_with_its_shell(self):
        self.lock_fixture()
        (self.d/"fabric-recover-mock.a").touch()
        gone = subprocess.Popen(["true"])
        gone.wait()
        # Neither a shell that never answered nor one that is exiting may keep
        # systemd from starting the next.
        for state, code in (("absent", 0), ("exiting", 0)):
            self.shell(state)
            start = time.monotonic()
            self.invoke("libexec/fabric-shell-session", "started", env=dict(self.env, MAINPID=str(gone.pid)), status=code)
            self.assertLess(time.monotonic() - start, 5)
            self.assertEqual(self.requests(), ["fabric-recover-mock.a"])
        shell = subprocess.Popen(["sleep", "30"])
        self.addCleanup(lambda: (shell.kill(), shell.wait()))
        adopt = subprocess.Popen(["libexec/fabric-shell-session", "started"], stderr=subprocess.DEVNULL,
                                 env=dict(self.env, MAINPID=str(shell.pid)))
        self.until(lambda: (self.d/"calls").exists() and "lock request" in (self.d/"calls").read_text())
        shell.kill()
        shell.wait()
        self.assertEqual(adopt.wait(5), 75)
        self.assertEqual(self.requests(), ["fabric-recover-mock.a"])
        unit = Path("system/systemd-user/fabric-shell.service").read_text()
        self.assertIn("ExecStartPost=-/usr/lib/fabric/fabric-shell-session started\n", unit)

    def test_every_order_of_request_and_start_locks(self):
        """The steps of a start fall before any step of a request: file, calls, pauses."""
        tested = 0
        for budget in (.15, 1):
            for check in range(6):
                for ready in range(check, 9):
                    for adopt in range(ready, 11):
                        with self.subTest(budget=budget, check=check, ready=ready, adopt=adopt):
                            self.assertTrue(self.order(budget, check, ready, adopt))
                            tested += 1
        self.assertGreater(tested, 300)

    def order(self, budget, *when):
        shell = dict(ready=False, locked=False, recover=False)
        marker = self.d/"fabric-recover-mock"
        clock = Clock()
        keep = fabric_session.keep_request
        step, busy = 0, False

        def check():
            # The start script's loop, which test_parallel_lock_requests runs for real.
            for path in self.d.glob("fabric-recover-mock*"):
                shell["recover"] = True
                path.unlink()

        def ready():
            shell.update(ready=True, locked=shell["recover"])

        def adopt():
            fabric_session.adopt_requests(str(os.getpid()))

        events = list(zip(when, (check, ready, adopt)))

        def tick(last=False):
            nonlocal step, busy
            if busy:
                return
            busy = True
            while events and (last or events[0][0] <= step):
                events.pop(0)[1]()
            step += 1
            busy = False

        def run(*args, timeout=2):
            tick()
            if not shell["ready"]:
                raise fabric_session.Failure("shell unavailable", 69)
            if args[-1] == "request":
                shell["locked"] = True
            return "requested" if shell["locked"] else "unlocked"

        def kept():
            tick()
            files = keep()
            tick()
            return files

        def pause(seconds):
            tick()
            clock.now += seconds

        env = dict(self.env, HYPRLAND_INSTANCE_SIGNATURE="mock")
        with mock.patch.multiple(fabric_session, run=run, keep_request=kept,
                                 time=mock.Mock(monotonic=clock.monotonic, sleep=pause)), \
                mock.patch.dict(os.environ, env, clear=True):
            try:
                fabric_session.request_lock(budget)
                self.assertTrue(shell["locked"], "accepted without a lock")
            except fabric_session.Failure as e:
                self.assertEqual(e.code, 75)
            tick(last=True)
        return shell["locked"] and not marker.exists() and not self.requests()

    def test_lock_callers_use_the_kept_request(self):
        call = "fabric-ipc lock lock"
        self.assertIn(f'" + SHIFT + L", hl.dsp.exec_cmd("{call}")', Path("share/hypr/hyprland.lua").read_text())
        for path in ("share/config/menu.json", "share/config/commands.json"):
            self.assertIn(f'"{call}"', Path(path).read_text())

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
