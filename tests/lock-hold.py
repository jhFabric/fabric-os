"""The lock client without a shell, against a compositor made of one socket. No live session."""
import os
from pathlib import Path
import re
import socket
import struct
import subprocess
import sys
import tempfile
import threading
import time
import unittest
from unittest import mock

sys.path.insert(0, str(Path("share/python").absolute()))
import fabric_session

CLIENT = Path("libexec/fabric-lock-hold").absolute()
UNITS = Path("system/systemd-user")
MANAGER = "ext_session_lock_manager_v1"
# Requests that would end the lock: unlock_and_destroy, or destroying the lock object.
LOCK_OBJECT = 5


def event(target, opcode, body=b""):
    return struct.pack("=IHH", target, opcode, 8 + len(body)) + body


def string(value):
    raw = value.encode() + b"\0"
    return struct.pack("=I", len(raw)) + raw + b"\0" * (-len(raw) % 4)


class Compositor(threading.Thread):
    """Speaks just enough Wayland; `answer` says what follows the lock request."""
    def __init__(self, path, answer, on_lock=lambda: None):
        super().__init__(daemon=True)
        self.answer, self.on_lock = answer, on_lock
        self.requests, self.closed = [], False
        self.server = socket.socket(socket.AF_UNIX)
        self.server.bind(str(path))
        self.server.listen(1)
        self.start()

    def run(self):
        try:
            client, _ = self.server.accept()
        except OSError:
            return
        data = b""
        with client:
            while True:
                try:
                    more = client.recv(4096)
                except ConnectionError:
                    more = b""
                if not more:
                    self.closed = True
                    return
                data += more
                while len(data) >= 8:
                    target, opcode, size = struct.unpack_from("=IHH", data)
                    if len(data) < size:
                        break
                    body, data = data[8:size], data[size:]
                    self.requests.append((target, opcode))
                    if not self.reply(client, target, opcode, body):
                        return

    def reply(self, client, target, opcode, body):
        if (target, opcode) == (1, 0):
            names = ["wl_compositor", "wl_output"] + ([MANAGER] if self.answer != "missing" else [])
            for number, name in enumerate(names, 7):
                # In small pieces: an event may arrive in several reads.
                for part in re.findall(b"(?s).{1,5}", event(2, 0, struct.pack("=I", number) + string(name) + struct.pack("=I", 1))):
                    client.sendall(part)
            client.sendall(event(3, 0, struct.pack("=I", 0)) + event(1, 1, struct.pack("=I", 3)))
        elif (target, opcode) == (2, 0):
            assert struct.unpack_from("=I", body)[0] == 9, "bound another global"
        elif (target, opcode) == (4, 1):
            self.on_lock()
            if self.answer == "gone":
                return False
            reply = {"locked": event(LOCK_OBJECT, 0), "finished": event(LOCK_OBJECT, 1), "silent": b"",
                     "error": event(1, 0, struct.pack("=II", 4, 0) + string("PRIVATE_TEXT"))}[self.answer]
            client.sendall(reply)
        return True


class LockHold(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.d = Path(tmp.name)
        self.env = dict(HOME=tmp.name, XDG_RUNTIME_DIR=tmp.name, WAYLAND_DISPLAY="double",
                        HYPRLAND_INSTANCE_SIGNATURE="mock", PATH=f"{tmp.name}:{Path('bin').absolute()}:/usr/bin")
        self.say("unit", "failed")
        self.say("locked", "false")
        self.fake("systemctl", f"""
case "$*" in
  *MainPID*) cat "$HOME/shell" 2>/dev/null || echo MainPID=0 ;;
  *ActiveState*) [[ $(cat "$HOME/unit") != error ]] && cat "$HOME/unit" ;;
  "--user start fabric-lock-hold.service") exec {CLIENT} ;;
  *) exit 1 ;;
esac""")
        self.fake("hyprctl", '[[ $1 == locked ]] && cat "$HOME/locked"')
        self.fake("qs", "echo 'No running instances' >&2; exit 255")
        self.marker = self.d/"fabric-recover-mock"
        self.marker.touch()

    def say(self, name, value):
        (self.d/name).write_text(value + "\n")

    def fake(self, name, body):
        path = self.d/name
        path.write_text('#!/bin/bash\necho "' + name + ' $*" >>"$HOME/calls"\n' + body + "\n")
        path.chmod(0o700)

    def compositor(self, answer, covers=False):
        path = self.d/"double"
        path.unlink(missing_ok=True)
        double = Compositor(path, answer, (lambda: self.say("locked", "true")) if covers else (lambda: None))
        self.addCleanup(double.server.close)
        return double

    def client(self, status):
        p = subprocess.run([CLIENT], env=self.env, text=True, capture_output=True, timeout=20)
        self.assertEqual(p.returncode, status, p.stderr)
        self.assertNotIn("Traceback", p.stderr)
        self.assertNotIn("PRIVATE", p.stdout + p.stderr)
        return (p.stdout or p.stderr).strip()

    def never_unlocks(self, double):
        double.join(5)
        self.assertEqual([r for r in double.requests if r[0] == LOCK_OBJECT], [])

    def test_confirmation(self):
        double = self.compositor("locked")
        self.assertEqual(self.client(0), "session locked without a shell")
        self.assertEqual(double.requests, [(1, 1), (1, 0), (2, 0), (4, 1)])
        self.never_unlocks(double)
        self.assertTrue(double.closed)
        # The next shell needs the request to take the lock over.
        self.assertTrue(self.marker.exists())

    def test_refusal(self):
        double = self.compositor("finished")
        self.assertIn("refused the lock", self.client(75))
        self.never_unlocks(double)
        # Refused because another client was faster: covered all the same.
        self.compositor("finished", covers=True)
        self.assertEqual(self.client(0), "already locked")

    def test_already_locked_asks_for_nothing(self):
        # Hyprland would take the lock from the client that has it.
        self.say("locked", "true")
        double = self.compositor("locked")
        self.assertEqual(self.client(0), "already locked")
        self.assertEqual(double.requests, [])

    def test_silence_ends_at_the_deadline(self):
        names = dict(__file__=str(CLIENT), __name__="client")
        with mock.patch.object(fabric_session, "main"):
            exec(compile(CLIENT.read_text(), str(CLIENT), "exec"), names)
        self.assertGreater(names["DEADLINE"], 5)
        for answer in ("silent", "deaf"):
            double = self.compositor("silent")
            if answer == "deaf":     # not even the globals
                double.reply = lambda *a: True
            names["DEADLINE"] = .5
            start = time.monotonic()
            with mock.patch.dict(os.environ, self.env, clear=True), self.assertRaises(fabric_session.Failure) as raised:
                names["hold"]()
            self.assertEqual((raised.exception.code, str(raised.exception)), (124, "compositor did not confirm the lock"))
            self.assertLess(time.monotonic() - start, 3)
            self.never_unlocks(double)

    def test_lost_connection_error_and_missing_protocol(self):
        for answer, message in (("gone", "connection to the compositor lost"),
                                ("error", "compositor reported a protocol error"),
                                ("missing", "compositor has no session lock protocol")):
            double = self.compositor(answer)
            self.assertIn(message, self.client(1), answer)
            self.never_unlocks(double)
        (self.d/"double").unlink()
        self.assertIn("connection to the compositor lost", self.client(1))

    def test_only_a_failed_shell_with_a_request(self):
        double = self.compositor("locked")
        for state in ("active", "activating", "deactivating", "inactive", "reloading"):
            self.say("unit", state)
            self.assertIn("nothing to do", self.client(0), state)
        # Not knowing the shell's state is an error, not a reason to stay quiet.
        self.say("unit", "error")
        self.client(1)
        # Six restarts asked for (exit 75) leave no marker, nor does another session.
        self.say("unit", "failed")
        self.marker.rename(self.d/"fabric-recover-mock2")
        self.assertIn("no crash and no lock request", self.client(0))
        self.assertEqual(double.requests, [])

    def test_lock_request_after_the_shell_has_failed(self):
        self.marker.unlink()
        for call in (("lock", "lock"), ("lock", "cover")):
            self.say("locked", "false")
            double = self.compositor("locked", covers=True)
            start = time.monotonic()
            p = subprocess.run(["fabric-ipc", *call], env=self.env, text=True, capture_output=True, timeout=20)
            self.assertEqual((p.returncode, p.stdout), (0, ""), p.stderr)
            self.assertLess(time.monotonic() - start, 5)
            self.never_unlocks(double)
            kept = list(self.d.glob("fabric-recover-mock.*"))
            self.assertEqual(len(kept), 1, "the next shell must take the lock over")
            kept[0].unlink()
        # The client failed: the request is still kept and the caller is told.
        self.say("locked", "false")
        self.compositor("finished")
        p = subprocess.run(["fabric-ipc", "lock", "lock"], env=self.env, text=True, capture_output=True, timeout=20)
        self.assertEqual(p.returncode, 75)
        self.assertEqual(len(list(self.d.glob("fabric-recover-mock.*"))), 1)
        # A shell that is only being replaced gets the request, not the client.
        (self.d/"calls").unlink()
        self.say("unit", "activating")
        p = subprocess.run(["fabric-ipc", "lock", "lock"], env=self.env, text=True, capture_output=True, timeout=20)
        self.assertEqual(p.returncode, 75)
        self.assertNotIn("start fabric-lock-hold", (self.d/"calls").read_text())

    def hung_shell(self, age=60):
        """A process that never answers, as the active shell."""
        shell = subprocess.Popen(["sleep", "60"])
        self.addCleanup(shell.wait)
        self.addCleanup(shell.kill)
        self.say("unit", "active")
        since = int((time.monotonic() - age) * 1e6)
        self.say("shell", f"MainPID={shell.pid}\nActiveState=active\nActiveEnterTimestampMonotonic={since}")
        self.fake("qs", "exec sleep 5")
        self.marker.unlink(missing_ok=True)
        return shell

    def request(self):
        start = time.monotonic()
        p = subprocess.run(["fabric-ipc", "lock", "lock"], env=self.env, text=True, capture_output=True, timeout=20)
        self.assertNotIn("Traceback", p.stderr)
        self.assertLess(time.monotonic() - start, 13)
        return p.returncode

    def test_a_hung_shell_is_covered_then_ended(self):
        shell = self.hung_shell()
        seen = []

        def state():
            self.say("locked", "true")
            seen.append(Path(f"/proc/{shell.pid}/stat").read_text().split()[2])
        double = self.compositor("locked")
        double.on_lock = state
        self.assertEqual(self.request(), 0)
        self.assertEqual(seen, ["T"], "the shell could lock at the same moment")
        self.assertEqual(shell.wait(5), -9)
        self.never_unlocks(double)
        self.assertEqual(len(list(self.d.glob("fabric-recover-mock.*"))), 1, "the next shell must take the lock over")

    def test_a_hung_shell_that_holds_the_lock_is_only_ended(self):
        shell = self.hung_shell()
        self.say("locked", "true")
        double = self.compositor("locked")
        self.assertEqual(self.request(), 0)
        self.assertEqual(shell.wait(5), -9)
        self.assertEqual(double.requests, [])

    def test_a_hung_shell_never_stays_stopped(self):
        shell = self.hung_shell()
        self.compositor("finished")
        self.assertEqual(self.request(), 75)
        self.assertEqual(shell.wait(5), -9)

    def test_a_starting_shell_is_left_alone(self):
        shell = self.hung_shell(age=5)
        double = self.compositor("locked")
        self.assertEqual(self.request(), 75)
        self.assertIsNone(shell.poll())
        self.assertNotEqual(Path(f"/proc/{shell.pid}/stat").read_text().split()[2], "T")
        self.assertEqual(double.requests, [])

    def test_units(self):
        shell = (UNITS/"fabric-shell.service").read_text()
        for line in ("OnFailure=fabric-lock-hold.service", "RestartMode=direct",
                     "After=graphical-session.target fabric-lock-hold.service"):
            self.assertIn(line + "\n", shell)
        hold = (UNITS/"fabric-lock-hold.service").read_text()
        for line in ("Type=oneshot", "Requisite=graphical-session.target", "PartOf=graphical-session.target",
                     "ExecStart=/usr/lib/fabric/fabric-lock-hold"):
            self.assertIn(line + "\n", hold)
        self.assertNotIn("Restart=", hold)

    def test_package(self):
        root = self.d/"root"
        subprocess.run(["make", "-s", f"DESTDIR={root}", "PREFIX=/usr", "install"], check=True, capture_output=True)
        # As installed, the client finds its module without a checkout.
        client = root/"usr/lib/fabric/fabric-lock-hold"
        self.say("unit", "active")
        p = subprocess.run([client], env=self.env, text=True, capture_output=True, timeout=20)
        self.assertEqual(p.returncode, 0, p.stderr)


if __name__ == "__main__":
    unittest.main()
