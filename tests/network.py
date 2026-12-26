"""NetworkState.qml in an offscreen shell with a stand-in for nmcli: what it
parses, that two readers share one read, and a change during a read."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile

SHELL = """
import QtQuick
import Quickshell
import qs
import qs.components
ShellRoot {
  Item { property var a: NetworkState.devices }
  Item { property var b: NetworkState.connections }
  Timer { interval: 700; running: true; onTriggered: NetworkState.toggleWifi() }
  Timer { interval: 2600; running: true; onTriggered: {
    console.log("RESULT " + JSON.stringify({ devices: NetworkState.devices, wifi: NetworkState.wifi,
      connections: NetworkState.connections, on: NetworkState.wifiOn, address: NetworkState.address,
      tunnel: NetworkState.tunnelAddress }))
    Qt.exit(75) } }
}
"""
# The monitor reports a change 0.3 s in, while the first read (0.6 s) runs:
# only a second read sees the tunnel up.
NMCLI = r"""#!/bin/bash
case "$*" in
  monitor) sleep 0.3; touch "$HOME/up"; echo changed; exec sleep 20 ;;
  "-t -f DEVICE,TYPE,STATE,CONNECTION device")
    echo read >>"$HOME/reads"; sleep 0.6
    echo 'eth0:ethernet:connected:Wired\: home'; echo 'wlan0:wifi:disconnected:' ;;
  "radio wifi") echo enabled ;;
  *"device wifi list"*) printf '%s\n' ' :40:WPA2:cafe' '*:70:WPA2:a\:b' ' :90:WPA2:cafe' ' :99::' ;;
  "-t -f NAME,UUID,TYPE,ACTIVE connection show")
    [[ -e $HOME/up ]] && a=yes || a=no
    echo 'Wired\: home:u1:802-3-ethernet:yes'; echo "office:u2:wireguard:$a" ;;
  "-t -f DEVICE,STATE device") printf '%s\n' eth0:connected wlan0:disconnected ;;
  "-g IP4.ADDRESS device show eth0") echo 192.0.2.5/24 ;;
  "-t -f UUID,TYPE connection show --active") echo u1:802-3-ethernet; [[ -e $HOME/up ]] && echo u2:wireguard ;;
  "-g IP4.ADDRESS connection show u2") echo 198.51.100.2/32 ;;
  *) echo "$*" >>"$HOME/other" ;;
esac
"""
RUN = """pragma Singleton
import Quickshell
Singleton { function cmd(c) { Quickshell.execDetached(["bash", "-c", c]) } }
"""

with tempfile.TemporaryDirectory() as home:
    root = Path(home)
    config = root / ".config/quickshell/fabric"
    (config / "components").mkdir(parents=True)
    for name in ("NetworkState.qml", "NetworkEvents.qml", "Nm.js"):
        shutil.copy(Path("shell") / name, config)
    shutil.copy("shell/components/Command.qml", config / "components")
    (config / "components/Run.qml").write_text(RUN)
    (config / "shell.qml").write_text(SHELL)
    (root / "nmcli").write_text(NMCLI)
    (root / "nmcli").chmod(0o700)
    env = dict(PATH=f"{home}:{os.environ['PATH']}", HOME=home, XDG_RUNTIME_DIR=home,
               LANG="C.UTF-8", QT_QPA_PLATFORM="offscreen")
    p = subprocess.run(["qs", "-n", "-c", "fabric"], env=env, timeout=30, text=True,
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
    assert p.returncode == 75, p.stdout
    got = json.JSONDecoder().raw_decode(p.stdout.split("RESULT ", 1)[1])[0]
    assert got["devices"][0] == dict(device="eth0", type="ethernet", state="connected", connection="Wired: home"), got
    assert [(n["ssid"], n["signal"], n["inUse"]) for n in got["wifi"]] == [("a:b", 70, True), ("cafe", 40, False)], got
    assert got["connections"][1] == dict(name="office", uuid="u2", type="wireguard", active=True), got
    assert (got["address"], got["tunnel"]) == ("192.0.2.5/24", "198.51.100.2/32"), got
    assert (root / "other").read_text() == "radio wifi off\n", "the Wi-Fi switch"
    assert len((root / "reads").read_text().split()) == 2, "one read per change, for all readers"
print("network state: ok")
