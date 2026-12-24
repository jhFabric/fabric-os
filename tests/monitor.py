"""Use an isolated, offscreen QS engine with synthetic network events only."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

with tempfile.TemporaryDirectory() as home:
    root = Path(home)
    config = root/".config/quickshell/fabric"
    config.mkdir(parents=True)
    env = dict(PATH=f"{home}:/usr/bin", HOME=home, XDG_RUNTIME_DIR=home,
               LANG="C.UTF-8", QT_QPA_PLATFORM="offscreen")
    shutil.copy("shell/NetworkEvents.qml", config)
    (config/"shell.qml").write_text("""
import QtQuick
import Quickshell
import Quickshell.Io
import qs
ShellRoot {
  id: root
  property int listeners: 0
  Connections { target: Quickshell; function onReloadCompleted() { Quickshell.inhibitReloadPopup() } }
  Connections { target: NetworkEvents; function onChanged() { root.listeners++ } }
  Connections { target: NetworkEvents; function onChanged() { root.listeners++ } }
  IpcHandler {
    target: "fixture"
    function count(): string { return String(root.listeners) }
    function refresh(): void { Qt.callLater(() => Quickshell.reload(false)) }
    function finish(): string { Qt.exit(75); return "accepted" }
  }
}
""")
    (root/"nmcli").write_text('#!/bin/bash\necho $$ >> "$HOME/children"\necho event\nexec sleep 12\n')
    (root/"nmcli").chmod(0o700)

    def call(method):
        return subprocess.run(["bin/fabric-ipc", "fixture", method], env=env, timeout=3,
                              text=True, capture_output=True).stdout.strip()

    def children():
        return [int(n) for n in (root/"children").read_text().splitlines()]

    def alive():
        running = []
        for pid in children():
            try:
                stat = Path(f"/proc/{pid}/stat").read_text()
            except FileNotFoundError:
                continue
            # A container PID 1 may not reap its children. A zombie is dead,
            # not a leaked monitor, and cannot execute any more commands.
            if stat.rsplit(")", 1)[1].split()[0] != "Z":
                running.append(pid)
        return running

    with subprocess.Popen(["qs", "-n", "-c", "fabric"], env=env) as shell:
        try:
            for cycle in (1, 2):
                deadline = time.monotonic() + 4
                while time.monotonic() < deadline:
                    time.sleep(.12)
                    if call("count") == "2" and len(children()) == cycle:
                        break
                else:
                    raise RuntimeError("two subscribers did not share one event")
                assert len(alive()) == 1
                if cycle == 1:
                    call("refresh")
            assert call("finish") == "accepted"
            assert shell.wait(3) == 75
        finally:
            if shell.poll() is None:
                shell.terminate()
                shell.wait(3)
    time.sleep(.15)
    assert not alive()
print("monitor reload and cooperative exit: ok")
