"""The NVIDIA resume workaround: the pragma line and its runtime semantics.

Static: shell/shell.qml and shell/greeter.qml carry
`//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1` in the pragma header,
the lines before the first import. Quickshell stops scanning there, so the
same line below the imports would be inert, and a missing line fails here.

Dynamic: an offscreen Quickshell runs a probe whose pragma header is copied
verbatim from each real file. It proves that the shell process sees the
value, that programs it starts (Process and execDetached, the paths
shell/components/Run.qml uses) do not inherit it, and that a value set in
the session wins and reaches those programs as usual. Removing the pragma
line from a real file fails the first scenario.
"""
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

PRAGMA = "//@ pragma DefaultEnv __NV_DISABLE_EXPLICIT_SYNC=1"
FILES = ["shell/shell.qml", "shell/greeter.qml"]

PROBE_BODY = """
import QtQuick
import Quickshell
import Quickshell.Io
ShellRoot {
  Component.onCompleted: {
    var v = Quickshell.env("__NV_DISABLE_EXPLICIT_SYNC")
    if (v === null || v === undefined) v = "UNSET"
    var out = Quickshell.env("PROBE_OUT")
    child.command = ["sh", out + "/report-process.sh", v, out]
    child.running = true
    Quickshell.execDetached(["sh", out + "/report-detached.sh", out])
    quitTimer.running = true
  }
  Process { id: child }
  Timer { id: quitTimer; interval: 2500; onTriggered: Qt.quit() }
}
"""

REPORT_PROCESS = """#!/bin/sh
v=$(printenv __NV_DISABLE_EXPLICIT_SYNC) || v=UNSET
printf '%s\\n' "$v" > "$2/process.txt"
printf 'shell=%s\\n' "$1" > "$2/result.txt"
"""

REPORT_DETACHED = """#!/bin/sh
v=$(printenv __NV_DISABLE_EXPLICIT_SYNC) || v=UNSET
printf '%s\\n' "$v" > "$1/execdetached.txt"
"""

failures = []


def fail(msg):
    failures.append(msg)
    print(f"FAIL: {msg}")


def header_pragmas(path):
    """The //@ pragma lines Quickshell scans: everything before the first import."""
    pragmas = []
    for line in Path(path).read_text().splitlines():
        if line.startswith("import"):
            break
        if line.startswith("//@ pragma "):
            pragmas.append(line)
    return pragmas


def run_probe(pragmas, session_value):
    """Run the offscreen probe once; return {shell, process, execdetached} or None."""
    with tempfile.TemporaryDirectory() as tmp:
        root = Path(tmp)
        probe = root / "probe"
        out = root / "out"
        run = root / "run"
        for d in (probe, out, run, root / "home", root / "config",
                  root / "cache", root / "data", root / "state"):
            d.mkdir()
        run.chmod(0o700)
        (probe / "shell.qml").write_text("\n".join(pragmas) + "\n" + PROBE_BODY)
        (out / "report-process.sh").write_text(REPORT_PROCESS)
        (out / "report-detached.sh").write_text(REPORT_DETACHED)
        env = {
            "PATH": "/usr/bin:/bin",
            "HOME": str(root / "home"),
            "XDG_RUNTIME_DIR": str(run),
            "XDG_CONFIG_HOME": str(root / "config"),
            "XDG_CACHE_HOME": str(root / "cache"),
            "XDG_DATA_HOME": str(root / "data"),
            "XDG_STATE_HOME": str(root / "state"),
            "LANG": "C.UTF-8",
            "QT_QPA_PLATFORM": "offscreen",
            "PROBE_OUT": str(out),
        }
        if session_value is not None:
            env["__NV_DISABLE_EXPLICIT_SYNC"] = session_value
        try:
            proc = subprocess.run(["qs", "-p", str(probe)], env=env, timeout=60,
                                  capture_output=True, text=True)
        except subprocess.TimeoutExpired:
            fail("probe did not exit within 60 s")
            return None
        deadline = time.time() + 15
        names = ("result.txt", "process.txt", "execdetached.txt")
        while time.time() < deadline:
            if all((out / n).exists() for n in names):
                break
            time.sleep(0.2)
        missing = [n for n in names if not (out / n).exists()]
        if missing:
            tail = (proc.stdout + proc.stderr)[-800:]
            fail(f"probe left {missing} unwritten (rc={proc.returncode}); output tail: {tail!r}")
            return None
        return {
            "shell": (out / "result.txt").read_text().strip().removeprefix("shell="),
            "process": (out / "process.txt").read_text().strip(),
            "execdetached": (out / "execdetached.txt").read_text().strip(),
        }


def expect(got, want, what):
    if got is None:
        return
    for key, value in want.items():
        if got[key] != value:
            fail(f"{what}: {key} is {got[key]!r}, expected {value!r}")


def main():
    if shutil.which("qs") is None:
        fail("qs (quickshell) not found in PATH; the dynamic probe cannot run")

    for f in FILES:
        pragmas = header_pragmas(f)
        if pragmas.count(PRAGMA) != 1:
            fail(f"{f}: expected exactly one `{PRAGMA}` before the first import, "
                 f"found {pragmas.count(PRAGMA)}")

    # The comment next to the pragma in shell.qml names reason, source and
    # the condition for removing the line; greeter.qml points at it.
    head = Path(FILES[0]).read_text().split("\nimport", 1)[0].lower()
    if "nvidia" not in head:
        fail(f"{FILES[0]}: the header comment does not name the NVIDIA driver bug")
    if "egl-wayland2" not in head and "#66" not in head:
        fail(f"{FILES[0]}: the header comment names no upstream report (source)")
    if "remove" not in head and "drop" not in head:
        fail(f"{FILES[0]}: the header comment states no condition for removing the line")

    if shutil.which("qs") is None:
        print("nvidia-resume: FAILED (see above)")
        return 1

    for f in FILES:
        pragmas = header_pragmas(f)
        if pragmas.count(PRAGMA) != 1:
            continue  # already reported statically; the probe would only repeat it
        # No session value: the shell sees 1, its children do not inherit it.
        expect(run_probe(pragmas, None),
               {"shell": "1", "process": "UNSET", "execdetached": "UNSET"},
               f"{f} without a session value")
    # A value set in the session wins and is inherited by children as usual.
    expect(run_probe(header_pragmas(FILES[0]), "0"),
           {"shell": "0", "process": "0", "execdetached": "0"},
           f"{FILES[0]} with __NV_DISABLE_EXPLICIT_SYNC=0 in the session")

    if failures:
        print(f"nvidia-resume: {len(failures)} failure(s)")
        return 1
    print("nvidia-resume: ok")
    return 0


if __name__ == "__main__":
    sys.exit(main())
