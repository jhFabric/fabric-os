"""The pairing agent against a stand-in for bluetoothd on a private bus."""
import json
import os
import select
import subprocess
from gi.repository import Gio, GLib

DEV = "/org/bluez/hci0/dev_AA_BB_CC_DD_EE_FF"
bus = Gio.bus_get_sync(Gio.BusType.SESSION, None)
ctx = GLib.MainContext.default()
seen, agent = [], None


def bluez(conn, sender, path, iface, method, args, inv):
    global agent
    seen.append((method, args.unpack()))
    agent = sender
    inv.return_value(None)


def prop(conn, sender, path, iface, key):
    return GLib.Variant("s", "<b>Phone</b>\n" + "x" * 60)


def expose(path, name, spec):
    bus.register_object(path, Gio.DBusNodeInfo.new_for_xml(
        f'<node><interface name="org.bluez.{name}">{spec}</interface></node>').interfaces[0], bluez, prop, None)


expose("/org/bluez", "AgentManager1", '<method name="RegisterAgent"><arg type="o" direction="in"/><arg type="s" direction="in"/></method>'
       '<method name="RequestDefaultAgent"><arg type="o" direction="in"/></method>')
expose(DEV, "Device1", '<method name="CancelPairing"/><property name="Alias" type="s" access="read"/>')
Gio.bus_own_name_on_connection(bus, "org.bluez", 0, None, None)
env = dict(os.environ, DBUS_SYSTEM_BUS_ADDRESS=os.environ["DBUS_SESSION_BUS_ADDRESS"])
proc = subprocess.Popen(["libexec/fabric-bluetooth-agent"], stdin=subprocess.PIPE, stdout=subprocess.PIPE, text=True, bufsize=1, env=env)


def until(condition, what):
    end = GLib.get_monotonic_time() + 5_000_000
    while not condition():
        assert GLib.get_monotonic_time() < end, what
        ctx.iteration(False)
        select.select([], [], [], 0.005)


def line():
    until(lambda: select.select([proc.stdout], [], [], 0)[0], "no line from the agent")
    return json.loads(proc.stdout.readline())


def call(method, sig=None, *args):
    box = []

    def done(source, result):
        try:
            box.append(source.call_finish(result).unpack())
        except GLib.Error as e:
            box.append(Gio.DBusError.get_remote_error(e))
    bus.call(agent, "/org/fabric/bluetooth/agent", "org.bluez.Agent1", method,
             GLib.Variant(sig, args) if sig else None, None, 0, 5000, None, done)
    return box


def result(box):
    until(lambda: box, "no answer to BlueZ")
    return box[0]


def reply(text):
    proc.stdin.write(text + "\n")


until(lambda: len(seen) == 2, "not registered")
assert seen[0] == ("RegisterAgent", ("/org/fabric/bluetooth/agent", "KeyboardDisplay")) and seen[1][0] == "RequestDefaultAgent"

box = call("RequestConfirmation", "(ou)", DEV, 1234)
m = line()
assert (m["ask"], m["code"]) == ("confirm", "001234"), m
assert m["device"].startswith("<b>Phone</b>xxx") and len(m["device"]) == 40, m
reply("yes")
assert result(box) == ()
box = call("RequestConfirmation", "(ou)", DEV, 1)
line(), reply("no")
assert result(box) == "org.bluez.Error.Rejected"

for method, answer, want in (("RequestPasskey", "=012345", (12345,)), ("RequestPasskey", "=12x", "org.bluez.Error.Rejected"),
                             ("RequestPinCode", "=0000", ("0000",)), ("RequestPinCode", "=", "org.bluez.Error.Rejected"),
                             ("RequestAuthorization", "yes", ())):
    box = call(method, "(o)", DEV)
    line(), reply(answer)
    assert result(box) == want, (method, answer, box)

# BlueZ gives up: the question goes, and a late answer hits nothing.
box = call("RequestConfirmation", "(ou)", DEV, 5)
line()
assert result(call("Cancel")) == ()
assert line() == {"done": True} and result(box) == "org.bluez.Error.Canceled"
reply("yes")

# A code to type on the device: shown once, gone when the device is paired.
for typed in (0, 1, 2):
    assert result(call("DisplayPasskey", "(ouq)", DEV, 42, typed)) == ()
assert line()["code"] == "000042"
bus.emit_signal(None, DEV, "org.freedesktop.DBus.Properties", "PropertiesChanged",
                GLib.Variant("(sa{sv}as)", ("org.bluez.Device1", {"Paired": GLib.Variant("b", True)}, [])))
assert line() == {"done": True}
result(call("DisplayPinCode", "(os)", DEV, "9999"))
assert line()["ask"] == "show"
reply("no")
until(lambda: seen[-1][0] == "CancelPairing", "pairing not cancelled")

# The shell goes away in the middle of a question: refused, and it ends.
box = call("RequestConfirmation", "(ou)", DEV, 6)
line()
proc.stdin.close()
assert result(box) == "org.bluez.Error.Rejected"
assert proc.wait(5) == 0
print("bluetooth agent: ok")
