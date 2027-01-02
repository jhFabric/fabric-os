"""Bounded Fabric IPC. Never put payloads, arguments or raw replies in diagnostics."""
import glob
import os
import signal
import subprocess
import sys
import tempfile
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


def recovery_marker():
    """The start script's marker (libexec/fabric-shell-session), None outside a session."""
    runtime, instance = (os.environ.get(k, "") for k in ("XDG_RUNTIME_DIR", "HYPRLAND_INSTANCE_SIGNATURE"))
    if runtime and instance and "/" not in instance:
        return f"{runtime}/fabric-recover-{instance}"


def discard(paths):
    for path in paths:
        try:
            os.unlink(path)
        except OSError:
            pass    # gone, or one lock too many at the next start


def keep_request():
    """One file per request, so that nobody can clear a newer one along with their own."""
    marker = recovery_marker()
    if marker:
        try:
            fd, path = tempfile.mkstemp(prefix=os.path.basename(marker) + ".", dir=os.path.dirname(marker))
            os.close(fd)
            return [path]
        except OSError:
            pass
    return []


def lock_accepted():
    """True once a shell that will stay has taken the request. Coverage is another matter."""
    try:
        return ipc("lock", "request") in ("requested", "secure")
    except Failure as e:
        if e.code != 66:
            raise
    # A shell from before `request`, still running until the next login.
    ipc("lock", "lock")
    return ipc("lock", "isLocked") == "true"


def running(pid):
    try:
        os.kill(int(pid), 0)    # existence only, no signal is sent
    except OSError:
        return False
    return True


def deliver_lock(kept, budget, pid=None):
    deadline = time.monotonic() + budget
    while True:
        try:
            if lock_accepted():
                discard(kept)
                return
            failure = Failure("lock request not accepted", 75)
        except Failure as e:
            failure = e
        if time.monotonic() >= deadline or (pid and not running(pid)):
            raise failure
        time.sleep(.1)


def shell_failed():
    """True once systemd has given up on the shell, so that none will come by itself."""
    return run("systemctl", "--user", "show", "-p", "ActiveState", "--value", "fabric-shell.service") == "failed"


def shell_pid(settled=0):
    """The active shell's PID once it has run for `settled` seconds, else None."""
    values = run("systemctl", "--user", "show", "-p", "MainPID", "-p", "ActiveState",
                 "-p", "ActiveEnterTimestampMonotonic", "fabric-shell.service")
    fields = dict(line.split("=", 1) for line in values.splitlines() if "=" in line)
    try:
        pid, since = int(fields["MainPID"]), int(fields["ActiveEnterTimestampMonotonic"]) / 1e6
    except (KeyError, ValueError):
        return None
    if pid and fields.get("ActiveState") == "active" and time.monotonic() - since >= settled:
        return pid


def shell_frozen():
    """True while replace_hung_shell() has stopped the shell: it cannot lock meanwhile."""
    pid = shell_pid()
    try:
        with open(f"/proc/{pid}/stat") as f:
            return f.read().rpartition(")")[2].split()[0] == "T"
    except (OSError, IndexError):
        return False


def compositor_locked():
    try:
        return run("hyprctl", "locked").strip() == "true"
    except Failure:
        return False


def hold_lock():
    """Cover the session without a shell (libexec/fabric-lock-hold)."""
    try:
        if not (shell_failed() or shell_frozen()):
            return False
        run("systemctl", "--user", "start", "fabric-lock-hold.service", timeout=27)
    except Failure:
        return False
    return compositor_locked()


def replace_hung_shell():
    """Cover the session, then end a shell that no longer answers.

    It is stopped first: Hyprland gives a second client the lock of the first,
    so the shell must not wake up and lock while fabric-lock-hold asks. Its end
    counts as a crash, and the next shell takes the lock over with a password
    field. A shell that is still starting is left alone.
    True when the session is covered."""
    try:
        pid = shell_pid(settled=30)
        if not pid:
            return False
        process = os.pidfd_open(pid)
        try:
            if shell_pid() != pid:
                return False
            signal.pidfd_send_signal(process, signal.SIGSTOP)
            try:
                return hold_lock()
            finally:
                signal.pidfd_send_signal(process, signal.SIGKILL)
        finally:
            os.close(process)
    except (Failure, OSError):
        return False


def request_lock(budget=6, silence=3):
    """Lock now, or leave the request to the next shell when none can take it.

    The file is written before the first call. Until a shell accepts, either
    this process, the start script or adopt_requests() still holds the request.
    A shell that hangs (no answer for `silence` seconds) is replaced.
    True when the session is covered without a shell; the file then stays, for
    the next shell to take the lock over."""
    kept = keep_request()
    try:
        return deliver_lock(kept, 0)
    except Failure as e:
        if kept and e.code == 69 and hold_lock():
            return True
        silent = kept and e.code == 124
    if silent:
        try:
            return deliver_lock(kept, silence)
        except Failure as e:
            if e.code == 124 and replace_hung_shell():
                return True
    try:
        deliver_lock(kept, budget)
    except Failure:
        if kept:
            raise Failure("no shell accepted the lock, request kept for the next one", 75) from None
        raise


def adopt_requests(pid, budget=20):
    """Take over requests made after a new shell's start script looked for them.

    Only looks once the shell answers: a later request reaches it directly.
    Ends with the shell, because systemd starts the next one only after this."""
    marker = recovery_marker()
    if not marker or not pid.isdecimal():
        raise Failure("no shell to serve", 2)
    deadline = time.monotonic() + budget
    while time.monotonic() < deadline:
        if not running(pid):
            return    # the next start reads the files
        try:
            ipc("lock", "state")
            break
        except Failure:
            time.sleep(.1)
    else:
        raise Failure("shell not ready, lock requests kept", 124)
    kept = [p for p in [marker, *glob.glob(glob.escape(marker) + ".*")] if os.path.exists(p)]
    if kept:
        deliver_lock(kept, deadline - time.monotonic(), pid)


def confirmed_lock(sleep=False, budget=4):
    """Ask for the lock, then ask for its state until the compositor covers it.

    Not `qs ipc wait`: the signal has no replay, so a confirmation between a
    query and the subscription went unnoticed until the budget ran out."""
    deadline = time.monotonic() + budget
    state = ipc("lock", "prepareSleep" if sleep else "request", timeout=min(.7, budget))
    if state == "requested":
        while deadline - time.monotonic() > .6:    # the rest is the final check's
            time.sleep(.05)
            try:
                if ipc("lock", "state", timeout=min(.55, deadline - time.monotonic())) != "requested":
                    break
            except Failure as e:
                if e.code != 124:
                    raise
    elif state != "secure":
        raise Failure("lock request failed", 75)
    remaining = deadline - time.monotonic()
    if remaining <= 0 or ipc("lock", "state", timeout=min(.55, remaining)) != "secure":
        raise Failure("screen coverage unconfirmed", 75)


def replaced_shell_lock(budget=15):
    """For sleep with a shell that gave no answer: replace it if it hangs, then
    wait until the one that runs now holds the lock and the sleep guard."""
    request_lock()
    deadline = time.monotonic() + budget
    while True:
        try:
            return confirmed_lock(sleep=True)
        except Failure:
            if time.monotonic() >= deadline:
                raise
            time.sleep(.2)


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
