#!/usr/bin/python3
"""Every command answers --help with its text and exit code 0, and does nothing
else: checked with an empty home, no session and stand-ins for programs."""
from pathlib import Path
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor

REPO = Path(__file__).resolve().parent.parent
commands = sorted([*REPO.glob("bin/fabric-*"), *REPO.glob("plugins/*/bin/fabric-*")])
# A thin wrapper: --help is hyprctl's own.
commands = [c for c in commands if c.name != "fabric-hyprctl"]


# Without the session, devices or network where bwrap may do that (not in CI).
SANDBOX = shutil.which("bwrap") and subprocess.run(
    ["bwrap", "--unshare-all", "--ro-bind", "/", "/", "true"], capture_output=True).returncode == 0


def check(command):
    with tempfile.TemporaryDirectory() as home:
        env = {"HOME": home, "XDG_RUNTIME_DIR": home, "PATH": "/usr/bin", "LC_ALL": "C.UTF-8",
               "FABRIC_SH": str(REPO/"share/sh")}
        sandbox = []
        if SANDBOX:
            sandbox = ["bwrap", "--unshare-all", "--ro-bind", "/", "/", "--dev", "/dev", "--proc", "/proc",
                       "--tmpfs", "/run", "--bind", home, home, "--die-with-parent", "--chdir", home]
        try:
            r = subprocess.run([*sandbox, str(command), "--help"], env=env, cwd=home, timeout=20,
                               stdin=subprocess.DEVNULL, capture_output=True, text=True)
        except subprocess.TimeoutExpired:
            return f"{command.name}: does not end"
        if r.returncode or len(r.stdout.strip()) < 20:
            return f"{command.name}: exit {r.returncode}, {r.stdout[:80]!r} {r.stderr[:120]!r}"
        # GTK makes an empty dconf folder as soon as it is loaded.
        wrote = [p.name for p in Path(home).iterdir() if p.name != "dconf"]
        if wrote:
            return f"{command.name}: wrote {wrote}"


with ThreadPoolExecutor(8) as pool:
    problems = [p for p in pool.map(check, commands) if p]
assert not problems, "\n".join(problems)
print(f"--help of {len(commands)} commands: ok")
