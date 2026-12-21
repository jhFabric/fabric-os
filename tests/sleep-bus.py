"""Private D-Bus fixture. No access to logind, a compositor or authentication."""
import os
from pathlib import Path
import select
import subprocess
import tempfile
import time
from gi.repository import Gio, GLib

name = "org.freedesktop.login1"
root = "/org/freedesktop/login1"
session = root + "/session/test"
user = root + "/user/test"
manager = name + ".Manager"
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
assert bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                     "RequestName", GLib.Variant("(su)", (name, 4)), None, Gio.DBusCallFlags.NONE,
                     1000, None).unpack()[0] == 1
pipes = []


def respond(conn, sender, path, interface, method, args, invocation):
    if method == "GetUser":
        invocation.return_value(GLib.Variant("(o)", (user,)))
    elif method == "Inhibit":
        assert args.unpack()[::3] == ("sleep", "delay")
        read, write = os.pipe()
        pipes.append(read)
        files = Gio.UnixFDList.new()
        index = files.append(write)
        os.close(write)
        invocation.return_value_with_unix_fd_list(GLib.Variant("(h)", (index,)), files)


def prop(conn, sender, path, interface, key):
    return {"Display": GLib.Variant("(so)", ("test", session)),
            "PreparingForSleep": GLib.Variant("b", False),
            "InhibitDelayMaxUSec": GLib.Variant("t", 5000000)}[key]


def expose(path, iface, spec):
    xml = f'<node><interface name="{name}.{iface}">{spec}</interface></node>'
    node = Gio.DBusNodeInfo.new_for_xml(xml)
    bus.register_object(path, node.interfaces[0], respond, prop, None)


expose(root, "Manager", """
<method name="GetUser"><arg type="u" direction="in"/><arg type="o" direction="out"/></method>
<method name="Inhibit"><arg type="s"/><arg type="s"/><arg type="s"/><arg type="s"/>
<arg type="h" direction="out"/></method>
<property name="PreparingForSleep" type="b" access="read"/>
<property name="InhibitDelayMaxUSec" type="t" access="read"/>""")
expose(user, "User", '<property name="Display" type="(so)" access="read"/>')


def wait_for(predicate):
    deadline = time.monotonic() + 4
    while not predicate():
        GLib.MainContext.default().iteration(False)
        if time.monotonic() > deadline or watcher.poll() is not None:
            raise RuntimeError("watcher did not complete transition")
        time.sleep(.005)


def transition(value):
    bus.emit_signal(None, root, manager, "PrepareForSleep", GLib.Variant("(b)", (value,)))


with tempfile.TemporaryDirectory() as tmp:
    d = Path(tmp)
    qs = d/"qs"
    qs.write_text("""#!/bin/bash
echo "$*" >>"$HOME/calls"
if [[ -f $HOME/fail ]]; then echo failed; else echo secure; fi
""")
    qs.chmod(0o700)
    env = dict(PATH=f"{tmp}:/usr/bin", HOME=tmp, XDG_RUNTIME_DIR=tmp,
               DBUS_SYSTEM_BUS_ADDRESS=os.environ["DBUS_SESSION_BUS_ADDRESS"])
    watcher = subprocess.Popen(["bin/fabric-lock-on-sleep"], env=env)
    try:
        ready = d/"fabric-sleep-ready"
        wait_for(ready.exists)
        bus.emit_signal(None, session, name+".Session", "Lock", None)
        wait_for(lambda: (d/"calls").exists() and "lock request" in (d/"calls").read_text())
        for cycle in range(3):
            transition(True)
            wait_for(lambda: select.select([pipes[-1]], [], [], 0)[0])
            assert not ready.exists() and os.read(pipes[-1], 1) == b""
            transition(False)
            wait_for(lambda: ready.exists() and len(pipes) == cycle + 2)
        (d/"fail").touch()
        transition(True)
        wait_for((d/"fabric-sleep-unconfirmed").exists)
        assert not select.select([pipes[-1]], [], [], 0)[0]
        (d/"fail").unlink()
        transition(False)
        wait_for(ready.exists)
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                      "ReleaseName", GLib.Variant("(s)", (name,)), None, Gio.DBusCallFlags.NONE, 1000, None)
        assert watcher.wait(3) != 0 and not ready.exists()
    finally:
        if watcher.poll() is None:
            watcher.terminate()
            watcher.wait(3)
        for fd in pipes:
            os.close(fd)
print("private sleep bus: ok")
