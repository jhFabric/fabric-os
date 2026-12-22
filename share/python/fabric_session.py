"""Bounded Fabric IPC. Never put payloads, arguments or raw replies in diagnostics."""
import os
import subprocess
import sys
import time

STATES = {"unlocked", "requested", "secure", "failed", "unknown"}
REPLIES = {
    ("lock", "state"): STATES,
    ("lock", "held"): STATES,
    ("lock", "request"): STATES,
    ("lock", "prepareSleep"): STATES,
    ("lock", "restart"): {"accepted", "deferred"},
    ("lock", "health"): {"ready", "unknown"},
    ("lock", "isLocked"): {"true", "false"},
    ("notifications", "dndOn"): {"true", "false"},
}


class Failure(Exception):
    def __init__(self, reason, code=1):
        super().__init__(reason)
        self.code = code


def run(*args, timeout=2):
    try:
        p = subprocess.run(args, stdin=subprocess.DEVNULL, capture_output=True,
                           timeout=timeout, env=dict(os.environ, LC_ALL="C.UTF-8"))
    except subprocess.TimeoutExpired:
        raise Failure("timeout", 124) from None
    except OSError:
        raise Failure("command unavailable", 127) from None
    if p.returncode:
        if b"No running instances" in p.stderr + p.stdout:
            raise Failure("shell unavailable", 69)
        raise Failure("command failed")
    try:
        return p.stdout.decode().removesuffix("\n")
    except UnicodeError:
        raise Failure("invalid response", 66) from None


def ipc(*args, timeout=None):
    if args == ("--show",):
        return run("qs", "-c", "fabric", "ipc", "show", timeout=2)
    if len(args) < 2:
        raise Failure("usage: fabric-ipc TARGET FUNCTION [ARG ...]", 2)
    limit = 0.6 if args[0] in ("osd", "media", "clock", "lock") else 2
    answer = run("qs", "-c", "fabric", "ipc", "call", *args, timeout=timeout or limit)
    allowed = REPLIES.get(args[:2])
    if allowed and not answer:
        raise Failure("empty response", 65)
    if ((allowed and answer not in allowed) or "not found." in answer or any(
            line.startswith(("Error:", "Not ready to accept queries", "Invalid arguments", "Failed to parse"))
            for line in answer.splitlines())):
        raise Failure("invalid response", 66)
    return answer


def main(fn):
    try:
        result = fn(*sys.argv[1:])
        if result:
            print(result)
    except Failure as e:
        print(f"{os.path.basename(sys.argv[0])}: {e}", file=sys.stderr)
        sys.exit(e.code)
    except OSError as e:
        print(f"session operation failed (errno {e.errno})", file=sys.stderr)
        sys.exit(1)


def confirmed_lock(sleep=False, budget=4):
    """Wait for a state change, then verify coverage even if the signal raced us."""
    deadline = time.monotonic() + budget
    state = ipc("lock", "prepareSleep" if sleep else "request", timeout=min(.7, budget))
    if state == "requested":
        wait = deadline - time.monotonic() - .55
        if wait > 0:
            try:
                run("qs", "-c", "fabric", "ipc", "wait", "lock", "confirmed", timeout=wait)
            except Failure as e:
                if e.code != 124:
                    raise
    elif state != "secure":
        raise Failure("lock request failed", 75)
    remaining = deadline - time.monotonic()
    if remaining <= 0 or ipc("lock", "state", timeout=min(.55, remaining)) != "secure":
        raise Failure("screen coverage unconfirmed", 75)


def diagnose():
    from pathlib import Path
    if not os.environ.get("XDG_RUNTIME_DIR"):
        raise Failure("no user session")
    runtime = Path(os.environ["XDG_RUNTIME_DIR"])
    state = Path(os.getenv("XDG_STATE_HOME") or Path.home()/".local/state")/"fabric"
    issues = []
    for unit in ("fabric-shell", "fabric-lock-on-sleep"):
        try:
            values = run("systemctl", "--user", "show", unit + ".service",
                         "-p", "MainPID", "-p", "NRestarts", "-p", "ActiveState")
            fields = dict(line.split("=", 1) for line in values.splitlines() if "=" in line)
            pid = int(fields["MainPID"])
            print(f"{unit} PID {pid}, restarts {int(fields['NRestarts'])}")
            if not pid or fields["ActiveState"] != "active":
                issues.append(unit + " inactive")
            if unit == "fabric-lock-on-sleep" and (runtime/"fabric-sleep-ready").read_text() != str(pid):
                issues.append("inhibitor unavailable")
        except (Failure, OSError, KeyError, ValueError):
            issues.append(unit + " unavailable")
    try:
        lock = ipc("lock", "state")
        print("lock", lock)
        if lock not in ("secure", "unlocked"):
            issues.append("lock transition or failure")
    except Failure as e:
        # Keep diagnostics useful without trusting error text with payload data.
        issues.append(f"lock unknown, IPC status {e.code}")
    for marker in (runtime/"fabric-sleep-unconfirmed", state/"shell-restart"):
        if marker.exists():
            issues.append(marker.name)
    # Count only monitor processes belonging to this user's Fabric unit.
    # FABRIC_PROC_ROOT redirects this read to a synthetic fixture in tests.
    proc_root = Path(os.getenv("FABRIC_PROC_ROOT") or "/proc")
    for name in ("nmcli", "gdbus"):
        count = 0
        for proc in proc_root.glob("[0-9]*"):
            try:
                if (proc.stat().st_uid == os.getuid() and (proc/"comm").read_text().strip() == name
                        and "/fabric-shell.service" in (proc/"cgroup").read_text()
                        and (proc/"cmdline").read_bytes().split(b"\0")[1:2] == [b"monitor"]):
                    count += 1
            except (OSError, UnicodeError):
                continue
        print(f"{name} monitors {count}")
        if count > 1:
            issues.append("duplicate " + name)
    checker = Path(__file__).with_name("fabric_config.py")
    for domain in ("plugins", "features", "bar", "menu", "commands"):
        try:
            run(sys.executable, "-IB", str(checker), "audit", domain)
        except Failure:
            issues.append(domain + ".json unavailable or invalid")
    if issues:
        raise Failure(", ".join(issues))


if __name__ == "__main__":
    main(diagnose)
