"""The lock's state machine with doubles for Quickshell, PAM and the compositor.

Nothing here locks a screen or authenticates: Lock.qml is loaded by Qt's own
test runner against stand-in modules, offscreen."""
from pathlib import Path
import subprocess
import tempfile

RUNNER = "/usr/lib/qt6/bin/qmltestrunner"

STUBS = {
    "Quickshell": {
        "Scope": "QtObject { default property list<QtObject> data }",
        "Quickshell": """QtObject {
  readonly property int processId: 17
  readonly property string shellDir: "/nonexistent"
  property var environment: ({ XDG_RUNTIME_DIR: "/run/test", HYPRLAND_INSTANCE_SIGNATURE: "mock", USER: "test" })
  property var detached: []
  property var exits: []
  function env(name) { const v = environment[name]; return v === undefined ? null : v }
  function execDetached(argv) { detached = detached.concat([argv.join(" ")]) }
}""",
    },
    "Quickshell.Io": {
        "Process": """QtObject {
  property var command: []
  property bool running: false
  property QtObject stdout
  signal exited(int code)
}""",
        "StdioCollector": "QtObject { property string text; signal streamFinished() }",
        "FileView": """QtObject {
  property string path
  property bool preload
  property bool blockWrites
  property bool printErrors
  property int writes: 0
  signal saveFailed()
  function setText(text) { writes++ }
}""",
        "IpcHandler": "QtObject { property string target }",
    },
    "Quickshell.Wayland": {
        "WlSessionLock": """QtObject {
  default property Component surface
  property bool locked: false
  property bool secure: false
  signal lockStateChanged()
  signal secureStateChanged()
  onLockedChanged: { if (!locked) secure = false; lockStateChanged() }
  onSecureChanged: secureStateChanged()
}""",
        "WlSessionLockSurface": "Item { property color color }",
        "IdleMonitor": "QtObject { property bool enabled; property real timeout; property bool respectInhibitors; property bool isIdle: false }",
    },
    "Quickshell.Services.Pam": {
        "PamContext": """QtObject {
  property string configDirectory
  property string config
  property string user
  property bool active: false
  property bool responseRequired: false
  property bool messageIsError: false
  property string message
  signal completed(int result)
  signal error(int err)
  signal pamMessage()
  function start() { active = true; return true }
  function abort() { active = false }
  function respond(text) {}
}""",
        "PamResult": "QtObject { enum Result { Success, Failed } }",
    },
    "qs": {"Theme": "QtObject { property color background; property color foreground; property color muted; property color base08; function glyph(n) { return \"\" } }",
           "Time": "QtObject { property var date: new Date() }"},
    "qs.components": {"Label": "Text {}",
                      "Field": "Item { property string text; property string placeholder; property real fontSize; property TextInput input: TextInput {}\n  signal key(var e)\n  signal accepted()\n  function takeFocus() {} }"},
    "qs.wallpaper": {"Wallpapers": "QtObject { property string current }"},
}
SINGLETONS = {"Quickshell", "Theme", "Time", "Wallpapers"}

CASES = """
import QtQuick
import QtTest
import Quickshell
import Quickshell.Services.Pam

TestCase {
  id: test
  name: "Lock"
  property var lock
  Component { id: lockComponent; Lock {} }

  function init() {
    Quickshell.detached = []
    Quickshell.exits = []
    lock = lockComponent.createObject(test)
    verify(lock)
  }
  function cleanup() { lock.destroy(); wait(0) }

  function password(result) {
    const pam = lock.testPam
    lock.submit("test")
    const started = pam.active
    pam.active = false
    pam.completed(result)
    return started
  }

  function test_only_the_compositor_makes_it_secure() {
    compare(lock.testApi.state(), "unlocked")
    compare(lock.testApi.request(), "requested")
    compare(lock.testApi.isLocked(), "true")
    // Correct credentials before the confirmation must not end the lock.
    password(PamResult.Success)
    compare(lock.testApi.state(), "requested")
    lock.testLock.secure = true
    compare(lock.testApi.state(), "secure")
    password(PamResult.Failed)
    compare(lock.testApi.state(), "secure")
    password(PamResult.Success)
    compare(lock.testApi.state(), "unlocked")
    compare(Quickshell.detached, ["uwsm app -- fabric-shell-restart --pending"])
  }

  function test_a_refused_lock_is_a_failure() {
    lock.testApi.request()
    lock.testLock.locked = false
    compare(lock.testApi.state(), "failed")
    compare(lock.testApi.restart("17"), "deferred")
    compare(lock.testApi.health("17"), "unknown")
    compare(lock.testApi.request(), "requested")
  }

  function test_restart_only_when_unlocked() {
    compare(lock.testApi.restart("16"), "deferred")
    lock.testApi.request()
    compare(lock.testApi.restart("17"), "deferred")
    compare(lock.testApi.health("17"), "unknown")
    lock.testLock.secure = true
    compare(lock.testApi.restart("17"), "deferred")
    compare(lock.testApi.health("17"), "ready")
    compare(lock.testApi.health("16"), "unknown")
    compare(Quickshell.exits, [])
  }

  function test_sleep_guard_blocks_authentication() {
    lock.testApi.request()
    lock.testLock.secure = true
    compare(lock.testApi.held(), "unknown")
    lock.submit("test")
    compare(lock.testApi.prepareSleep(), "secure")
    compare(lock.testApi.held(), "secure")
    // The check that was running reports success after the guard was taken.
    lock.testPam.completed(PamResult.Success)
    lock.testFinger.completed(PamResult.Success)
    compare(password(PamResult.Success), false)
    compare(lock.testApi.held(), "secure")
    lock.testApi.woke()
    compare(lock.testApi.held(), "unknown")
    password(PamResult.Success)
    compare(lock.testApi.state(), "unlocked")
  }

  function test_sleep_guard_blocks_restart() {
    lock.testApi.prepareSleep()
    lock.testLock.locked = false
    lock.requested = false
    lock.failed = false
    compare(lock.testApi.state(), "unlocked")
    compare(lock.testApi.restart("17"), "deferred")
    compare(Quickshell.exits, [])
  }

  // The shell accepted a restart and is about to exit: a lock taken now would
  // die with it, and the exit would look like an orderly one.
  function test_lock_after_accepted_restart_goes_to_the_successor() {
    compare(lock.testApi.restart("17"), "accepted")
    compare(Quickshell.exits, [75])
    for (const request of ["request", "prepareSleep", "lock"]) {
      const writes = lock.testHandover.writes
      const reply = lock.testApi[request]()
      if (request !== "lock") compare(reply, "unknown", request)
      compare(lock.testLock.locked, false, request)
      compare(lock.testHandover.writes, writes + 1, request)
      compare(lock.testApi.isLocked(), "false", request)
    }
    compare(lock.testHandover.path, "/run/test/fabric-recover-mock")
    compare(lock.testHandover.blockWrites, true)
    compare(Quickshell.detached, [])
    compare(lock.testApi.state(), "unknown")
    compare(lock.testApi.held(), "unknown")
    compare(lock.testApi.restart("17"), "deferred")
  }

  function test_recovery_locks() {
    Quickshell.environment = Object.assign({ FABRIC_RECOVER_LOCK: "1" }, Quickshell.environment)
    const recovered = lockComponent.createObject(test)
    compare(recovered.testApi.state(), "requested")
    recovered.destroy()
    delete Quickshell.environment.FABRIC_RECOVER_LOCK
  }

  // A check from before this sleep request says nothing about it.
  function test_stale_sleep_check_keeps_the_guard() {
    lock.testApi.prepareSleep()
    lock.testLock.secure = true
    lock.testRecovery.triggered()
    const check = lock.testSleepCheck
    compare(check.running, true)
    lock.testApi.prepareSleep()
    check.stdout.text = "b false\\n"
    check.stdout.streamFinished()
    check.running = false
    compare(lock.testApi.held(), "secure")
    lock.testRecovery.triggered()
    check.stdout.streamFinished()
    compare(lock.testApi.held(), "unknown")
    compare(lock.testApi.state(), "secure")
  }
}
"""

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    for module, types in STUBS.items():
        folder = root.joinpath("modules", *module.split("."))
        folder.mkdir(parents=True, exist_ok=True)
        lines = ["module " + module]
        for name, body in types.items():
            single = name in SINGLETONS
            (folder/f"{name}.qml").write_text(("pragma Singleton\n" if single else "") + "import QtQuick\n" + body + "\n")
            lines.append(("singleton " if single else "") + f"{name} 1.0 {name}.qml")
        (folder/"qmldir").write_text("\n".join(lines) + "\n")
    source = Path("shell/lock/Lock.qml").read_text()
    # The exit is recorded instead of ending the runner, and the inner objects
    # get names the cases can reach.
    for old, new in (("Qt.exit(75)", "Quickshell.exits = Quickshell.exits.concat([75])"),
                     ("  id: root\n", "  id: root\n  readonly property alias testApi: api\n"
                      "  readonly property alias testLock: sessionLock\n  readonly property alias testPam: pam\n"
                      "  readonly property alias testFinger: fprint\n  readonly property alias testRecovery: recovery\n"
                      "  readonly property alias testSleepCheck: sleepCheck\n"
                      "  readonly property alias testHandover: handover\n")):
        assert source.count(old) == 1, old
        source = source.replace(old, new)
    (root/"Lock.qml").write_text(source)
    (root/"tst_lock.qml").write_text(CASES)
    env = dict(HOME=tmp, XDG_RUNTIME_DIR=tmp, PATH="/usr/bin", LANG="C.UTF-8", QT_QPA_PLATFORM="offscreen",
               QML_DISABLE_DISK_CACHE="1")
    p = subprocess.run([RUNNER, "-import", str(root/"modules"), "-input", str(root/"tst_lock.qml")],
                       env=env, text=True, capture_output=True, timeout=60)
    if p.returncode or "0 failed" not in p.stdout:
        raise SystemExit(p.stdout + p.stderr)
print("lock state machine: ok")
