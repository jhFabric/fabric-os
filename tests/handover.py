"""A manual lock request across a shell replacement, end to end.

Real: Quickshell (offscreen), Lock.qml, fabric-ipc, fabric-shell-session and
its marker files. Doubles: the compositor's lock, idle detection and every
command Lock.qml starts. The test plays systemd and holds each transition at a
gate, so no case depends on timing. Nothing here locks a screen."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

FIXTURE = """
import QtQuick
import Quickshell
import Quickshell.Io
import qs.lock
ShellRoot { Lock {} }
"""
SESSION_LOCK = """
import QtQuick
import Quickshell.Io
QtObject {
  id: lock
  default property Component surface
  property bool locked: false
  property bool secure: false
  signal lockStateChanged()
  signal secureStateChanged()
  onLockedChanged: { if (!locked) secure = false; lockStateChanged() }
  onSecureChanged: secureStateChanged()
  property IpcHandler control: IpcHandler {
    target: "compositor"
    function confirm(): void { lock.secure = true }
    function leave(): void { Qt.exit(75) }
  }
}
"""
IDLE = """
import QtQuick
QtObject { property bool enabled; property real timeout; property bool respectInhibitors; property bool isIdle: false }
"""


def until(predicate, what):
    deadline = time.monotonic() + 10
    while not predicate():
        if time.monotonic() > deadline:
            raise RuntimeError("timeout: " + what)
        time.sleep(.02)


with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    config = root/".config/quickshell/fabric"
    shutil.copytree("shell", config)
    (config/"shell.qml").write_text(FIXTURE)
    (config/"lock/TestSessionLock.qml").write_text(SESSION_LOCK)
    (config/"lock/TestIdle.qml").write_text(IDLE)
    source = (config/"lock/Lock.qml").read_text()
    for old, new, count in (("  WlSessionLock {", "  TestSessionLock {", 1), ("    WlSessionLockSurface {", "    Rectangle {", 1),
                            ("  IdleMonitor {", "  TestIdle {", 2), ("Qt.exit(75)", 'console.info("exit accepted")', 1)):
        assert source.count(old) == count, old
        source = source.replace(old, new)
    (config/"lock/Lock.qml").write_text(source)
    commands = root/"commands"
    commands.mkdir()

    def fake(name, body):
        path = commands/name
        path.write_text("#!/bin/bash\n" + body + "\n")
        path.chmod(0o700)

    for name in ("uwsm", "busctl", "systemctl", "loginctl", "hyprctl", "notify-send", "fabric-security", "fabric-hyprctl"):
        fake(name, "exit 1")
    # The start itself waits at a gate, after the start script read its markers.
    fake("qs", 'if [[ $1 == -n ]]; then touch "$HOME/checked"; until [[ -e $HOME/go ]]; do sleep .02; done; fi\nexec /usr/bin/qs "$@"')
    env = dict(PATH=f"{commands}:{Path('bin').absolute()}:/usr/bin", HOME=tmp, XDG_RUNTIME_DIR=tmp,
               XDG_CONFIG_HOME=str(root/".config"), XDG_STATE_HOME=str(root/"state"), XDG_CACHE_HOME=str(root/"cache"),
               XDG_DATA_HOME=str(root/"data"), LANG="C.UTF-8", USER="test", QT_QPA_PLATFORM="offscreen",
               HYPRLAND_INSTANCE_SIGNATURE="mock")
    helper = "libexec/fabric-shell-session"
    shell = None
    log = open(root/"log", "a")

    def markers():
        return sorted(p.name for p in root.glob("fabric-recover-*"))

    def cli(*args):
        return subprocess.run(["bin/fabric-ipc", *args], env=env, text=True, capture_output=True, timeout=20)

    def ask(*args):
        p = cli(*args)
        return p.stdout.strip() if p.returncode == 0 else p.returncode

    def start(hold=False):
        global shell
        (root/"checked").unlink(missing_ok=True)
        (root/"go").unlink(missing_ok=True)
        shell = subprocess.Popen([helper], env=env, stdout=log, stderr=log)
        until((root/"checked").exists, "start script")
        if not hold:
            release()

    def release():
        (root/"go").touch()

    def started():
        """ExecStartPost, which systemd runs right after the exec."""
        subprocess.run([helper, "started"], env=dict(env, MAINPID=str(shell.pid)), stdout=log, stderr=log, timeout=30)

    def state(expected):
        until(lambda: ask("lock", "state") == expected, "state " + expected)

    def stopped():
        code = shell.wait(5)
        result = dict(SERVICE_RESULT="success", EXIT_CODE="exited", EXIT_STATUS=str(code)) if code >= 0 else \
            dict(SERVICE_RESULT="signal", EXIT_CODE="killed", EXIT_STATUS="KILL")
        subprocess.run([helper, "stopped"], env=dict(env, **result), check=True)
        return code

    def leave():
        cli("compositor", "leave")
        assert stopped() == 75

    def crash():
        shell.kill()
        stopped()

    def fresh():
        """An unlocked shell without any request."""
        for name in markers():
            (root/name).unlink()
        start()
        started()
        state("unlocked")

    def manual():
        return subprocess.Popen(["bin/fabric-ipc", "lock", "lock"], env=env, stdout=log, stderr=log)

    try:
        # L01-L03: normal request, repeated request, no restart afterwards.
        fresh()
        assert cli("lock", "lock").returncode == 0
        state("requested")
        assert ask("lock", "restart", str(shell.pid)) == "deferred"
        cli("compositor", "confirm")
        state("secure")
        assert cli("lock", "lock").returncode == 0 and ask("lock", "state") == "secure" and not markers()
        assert cli("lock", "cover").returncode == 0
        # L11: a crash while locked still locks the successor.
        crash()
        start()
        state("requested")
        crash()

        # L05: nobody listens. The request waits for the successor.
        fresh()
        assert ask("lock", "restart", str(shell.pid)) == "accepted"
        leave()
        assert not markers()
        request = manual()
        until(lambda: markers() or request.poll() is not None, "kept request")
        start()
        started()
        state("requested")
        assert request.wait(10) == 0 and not markers()
        crash()

        # L04: the exit is decided, the old shell still answers.
        fresh()
        assert ask("lock", "restart", str(shell.pid)) == "accepted"
        request = manual()
        until(markers, "kept request")
        assert ask("lock", "state") == "unknown" and request.poll() is None
        leave()
        start()
        state("requested")
        assert request.wait(10) == 0 and not markers()
        crash()

        # L04, L07: a caller without the command. The dying shell has written
        # the marker when its reply arrives, no later process has to.
        fresh()
        assert ask("lock", "restart", str(shell.pid)) == "accepted"
        fake("touch", "sleep 5; exec /usr/bin/touch \"$@\"")
        assert ask("lock", "request") == "unknown"
        assert markers() == ["fabric-recover-mock"]
        leave()
        (commands/"touch").unlink()
        start()
        state("requested")
        assert not markers()
        crash()

        # L06: the successor has read its markers but does not answer yet, and
        # the caller is gone before it does.
        fresh()
        assert ask("lock", "restart", str(shell.pid)) == "accepted"
        leave()
        start(hold=True)
        request = manual()
        until(markers, "kept request")
        request.kill()
        request.wait()
        release()
        started()
        state("requested")
        assert not markers()
        crash()

        # L09: the successor dies before it can lock. The next one still does.
        fresh()
        assert ask("lock", "restart", str(shell.pid)) == "accepted"
        leave()
        request = manual()
        until(markers, "kept request")
        request.kill()
        request.wait()
        start(hold=True)
        assert not markers()
        crash()
        start()
        state("requested")
        crash()
    except BaseException:
        log.flush()
        print((root/"log").read_text()[-3000:])
        raise
    finally:
        if shell and shell.poll() is None:
            shell.kill()
            shell.wait()
        log.close()
print("lock request handover: ok")
