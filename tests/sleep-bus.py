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
pipes = []
preparing = False


def respond(conn, sender, path, interface, method, args, invocation):
    if method == "GetUser":
        invocation.return_value(GLib.Variant("(o)", (user,)))
    elif method == "Inhibit":
        assert args.unpack()[::3] == ("sleep", "delay")
        if preparing:
            # logind grants no new delay lock during a transition.
            invocation.return_dbus_error(name + ".OperationInProgress", "in progress")
            return
        read, write = os.pipe()
        pipes.append(read)
        files = Gio.UnixFDList.new()
        index = files.append(write)
        os.close(write)
        invocation.return_value_with_unix_fd_list(GLib.Variant("(h)", (index,)), files)


def prop(conn, sender, path, interface, key):
    return {"Display": GLib.Variant("(so)", ("test", session)),
            "PreparingForSleep": GLib.Variant("b", preparing),
            "InhibitDelayMaxUSec": GLib.Variant("t", 2000000)}[key]


def expose(path, iface, spec, bus=bus):
    xml = f'<node><interface name="{name}.{iface}">{spec}</interface></node>'
    node = Gio.DBusNodeInfo.new_for_xml(xml)
    bus.register_object(path, node.interfaces[0], respond, prop, None)


def logind(bus):
    expose(root, "Manager", """
<method name="GetUser"><arg type="u" direction="in"/><arg type="o" direction="out"/></method>
<method name="Inhibit"><arg type="s"/><arg type="s"/><arg type="s"/><arg type="s"/>
<arg type="h" direction="out"/></method>
<property name="PreparingForSleep" type="b" access="read"/>
<property name="InhibitDelayMaxUSec" type="t" access="read"/>""", bus)
    expose(user, "User", '<property name="Display" type="(so)" access="read"/>', bus)


def wait_for(predicate):
    deadline = time.monotonic() + 4
    while not predicate():
        GLib.MainContext.default().iteration(False)
        if time.monotonic() > deadline or watcher.poll() is not None:
            raise RuntimeError("watcher did not complete transition")
        time.sleep(.005)


def transition(value):
    global preparing
    preparing = value
    bus.emit_signal(None, root, manager, "PrepareForSleep", GLib.Variant("(b)", (value,)))


def held():
    """The newest delay FD is still open in the watcher."""
    return not select.select([pipes[-1]], [], [], 0)[0]


def own(bus):
    assert bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                         "RequestName", GLib.Variant("(su)", (name, 4)), None, Gio.DBusCallFlags.NONE,
                         1000, None).unpack()[0] == 1


with tempfile.TemporaryDirectory() as tmp:
    d = Path(tmp)
    logind(bus)
    own(bus)
    ready, unconfirmed, calls = d/"fabric-sleep-ready", d/"fabric-sleep-unconfirmed", d/"calls"
    qs = d/"qs"
    # "absent" holds the number of calls a restarting shell still misses.
    qs.write_text("""#!/bin/bash
echo "$* ready=$([[ -e $HOME/fabric-sleep-ready ]] && echo yes || echo no)" >>"$HOME/calls"
n=$(cat "$HOME/absent" 2>/dev/null || echo 0)
if ((n > 0)); then echo $((n - 1)) >"$HOME/absent"; echo "No running instances" >&2; exit 255; fi
if [[ $* == *"updates woke" && -f $HOME/no-updates ]]; then exit 1; fi
if [[ -f $HOME/fail ]]; then echo failed; else echo secure; fi
""")
    qs.chmod(0o700)

    def start(address):
        return subprocess.Popen(["bin/fabric-lock-on-sleep"], env=dict(
            PATH=f"{tmp}:/usr/bin", HOME=tmp, XDG_RUNTIME_DIR=tmp, DBUS_SYSTEM_BUS_ADDRESS=address))

    address = os.environ["DBUS_SESSION_BUS_ADDRESS"]
    watcher = start(address)
    other = None
    try:
        wait_for(ready.exists)
        bus.emit_signal(None, session, name+".Session", "Lock", None)
        wait_for(lambda: calls.exists() and "lock request" in calls.read_text())
        for cycle in range(3):
            transition(True)
            wait_for(lambda: not held())
            assert not ready.exists() and os.read(pipes[-1], 1) == b""
            transition(False)
            wait_for(lambda: ready.exists() and len(pipes) == cycle + 2)
        # Readiness is announced only after the wake reset the lock's sleep
        # guard, otherwise that reset could hit the guard of a new request.
        assert "lock woke ready=no" in calls.read_text() and "lock woke ready=yes" not in calls.read_text()

        # Unconfirmed coverage keeps the FD for logind's whole delay.
        (d/"fail").touch()
        transition(True)
        wait_for(unconfirmed.exists)
        assert held() and not ready.exists()
        (d/"fail").unlink()
        # The next wake retries the lock. A failed update check is no lock failure.
        count = len(pipes)
        calls.unlink()
        transition(False)
        wait_for(ready.exists)
        assert "lock request" in calls.read_text() and held() and len(pipes) == count
        transition(True)
        wait_for(lambda: not held() and not unconfirmed.exists())
        (d/"no-updates").touch()
        calls.unlink()
        transition(False)
        wait_for(lambda: calls.exists() and "updates woke" in calls.read_text() and ready.exists())
        bus.emit_signal(None, session, name+".Session", "Lock", None)
        wait_for(lambda: "lock request" in calls.read_text())
        assert not unconfirmed.exists()
        (d/"no-updates").unlink()

        # A shell that restarts during the delay still gets the request.
        (d/"absent").write_text("3")
        transition(True)
        wait_for(lambda: not held())
        assert not unconfirmed.exists()
        transition(False)
        wait_for(ready.exists)

        # A dead watcher leaves no FD and no credible readiness.
        watcher.kill()
        watcher.wait(3)
        assert not held() and ready.read_text() == str(watcher.pid)
        # Its successor starts inside a transition: logind refuses the FD, the
        # lock is requested all the same and the FD follows after the wake.
        preparing = True
        calls.unlink()
        count = len(pipes)
        watcher = start(address)
        wait_for(lambda: calls.exists() and "lock prepareSleep" in calls.read_text())
        assert len(pipes) == count
        wait_for(lambda: not ready.exists())
        transition(False)
        wait_for(lambda: ready.exists() and len(pipes) == count + 1)
        assert ready.read_text() == str(watcher.pid) and held()

        # A new logind owner ends the watcher, its FD was the old owner's.
        bus.call_sync("org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus",
                      "ReleaseName", GLib.Variant("(s)", (name,)), None, Gio.DBusCallFlags.NONE, 1000, None)
        assert watcher.wait(3) != 0 and not ready.exists() and not held()

        # So does the loss of the bus itself.
        other = subprocess.Popen(["dbus-daemon", "--session", "--nofork", "--print-address=1",
                                  f"--address=unix:path={tmp}/other-bus"], stdout=subprocess.PIPE, text=True)
        address = other.stdout.readline().strip()
        flags = Gio.DBusConnectionFlags
        second = Gio.DBusConnection.new_for_address_sync(
            address, flags.AUTHENTICATION_CLIENT | flags.MESSAGE_BUS_CONNECTION, None, None)
        logind(second)
        own(second)
        watcher = start(address)
        wait_for(ready.exists)
        assert held()
        other.kill()
        other.wait(3)
        assert watcher.wait(3) != 0 and not held()
        assert not ready.exists() or ready.read_text() == str(watcher.pid)
    finally:
        for process in (watcher, other):
            if process and process.poll() is None:
                process.terminate()
                process.wait(3)
        for fd in pipes:
            os.close(fd)
print("private sleep bus: ok")
