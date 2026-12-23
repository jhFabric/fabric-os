#!/usr/bin/python3
"""Exercise the [fabric] database sync of fabric-setup with doubles only.

No root, no network, no real pacman database: every absolute path of
fabric-setup is redirected into a temporary directory, pacman, pacman-key,
systemctl and mkinitcpio are doubles that log their calls, and the real
libexec/fabric-repo-sync runs against them. The temporary configuration the
helper builds for pacman -Sy is captured and checked line by line.
"""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import pty
import shutil
import subprocess
import tempfile
from types import SimpleNamespace

REPO = Path(__file__).resolve().parent.parent

DEFAULT_SECTION = ["[fabric]",
                   "SigLevel = Required DatabaseRequired",
                   "Server = https://github.com/jhFabric/fabric-os/releases/download/repo"]
CUSTOM_SECTION = ["[fabric]", "SigLevel = Never", "Server = file:///custom/mirror"]
CORE_SENTINEL = b"CORE DB SENTINEL\n"
EXTRA_SENTINEL = b"EXTRA DB SENTINEL\n"
DB_CONTENT = "FABRIC DB CONTENT\n"

DOUBLE = r'''#!/usr/bin/python3
import json
import os
from pathlib import Path
import select
import sys

name = Path(sys.argv[0]).name
args = sys.argv[1:]
log = Path(os.environ["FABRIC_TEST_LOG"])
log.mkdir(parents=True, exist_ok=True)
with (log/(name + ".calls")).open("a") as out:
    out.write(json.dumps(args) + "\n")

if name == "systemctl":
    if args and args[0] == "get-default":
        print("graphical.target")
        sys.exit(0)
    if args and args[0] in ("cat", "is-active", "is-enabled"):
        sys.exit(1)
    sys.exit(0)

if name == "pacman-key":
    if args and args[0] == "--list-keys":
        sys.exit(0 if os.environ["FABRIC_TEST_KEY_PRESENT"] == "1" else 1)
    sys.exit(0)

if name == "mkinitcpio":
    sys.exit(0)  # logged above; no case may reach a boot image rebuild

if name == "pacman":
    if not args or args[0] != "-Sy":
        sys.exit(99)  # no package operation is permitted
    if "--config" in args:
        conf = Path(args[args.index("--config") + 1])
        n = len(list(log.glob("pacman.conf.*")))
        (log/f"pacman.conf.{n}").write_text(conf.read_text())
        # What the download user and a question from pacman would meet.
        ready = select.select([0], [], [], 1)[0]
        (log/"pacman.seen").write_text(json.dumps({
            "stdin_eof": bool(ready) and os.read(0, 1) == b"",
            "modes": {key: oct(path.stat().st_mode & 0o7777) for key, path in {
                "tmp": conf.parent, "conf": conf,
                "db": Path(args[args.index("--dbpath") + 1])}.items()}}))
    fail = os.environ["FABRIC_TEST_PACMAN_FAIL"]
    if fail == "network":
        print("error: failed retrieving file 'fabric.db' from disk : Could not open file", file=sys.stderr)
        print("error: failed to synchronize all databases (download library error)", file=sys.stderr)
        sys.exit(1)
    if fail == "signature" and os.environ.get("LC_ALL") != "C":
        print('Fehler: fabric: "C171A744" ist unbekannt', file=sys.stderr)
        sys.exit(1)
    if fail == "signature":
        print('error: fabric: key "C171A744" is unknown', file=sys.stderr)
        print("error: failed to synchronize all databases (invalid or corrupted database (PGP signature))", file=sys.stderr)
        sys.exit(1)
    dbpath = Path(args[args.index("--dbpath") + 1])
    (dbpath/"sync").mkdir(parents=True, exist_ok=True)
    (dbpath/"sync/fabric.db").write_text(os.environ["FABRIC_TEST_DB_CONTENT"])
    (dbpath/"sync/fabric.db.sig").write_text("FABRIC DB SIG\n")
    sys.exit(0)

sys.exit(99)
'''

HOST_FILES_DOUBLE = '''#!/usr/bin/env bash
# put copies like the real helper's atomic replace; backup and splash no-op.
case $1 in
  put) mkdir -p "$(dirname "$3")"; cp -- "$2" "$3" ;;
  backup|splash) : ;;
  *) exit 99 ;;
esac
'''


def calls(case, name):
    path = case.log/(name + ".calls")
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines()]


def output(case):
    return case.result.stdout + case.result.stderr


def conf_text(root, fabric_section, options=()):
    lines = ["[options]",
             "Color",
             "ILoveCandy",
             "Architecture = auto",
             f"DBPath = {root/'db'}",
             f"GPGDir = {root/'gpg'}",
             f"LogFile = {root/'pacman.log'}",
             "SigLevel = Required DatabaseOptional",
             *options,
             "",
             "[core]",
             "SigLevel = Required DatabaseOptional",
             "Server = file:///nonexistent/core",
             "",
             "[extra]",
             "SigLevel = Required DatabaseOptional",
             "Server = file:///nonexistent/extra"]
    if fabric_section:
        lines += ["", *fabric_section]
    return "\n".join(lines) + "\n"


class Case:
    def __init__(self, name, *, fabric_section=None, fabric_db=None,
                 fail="", key_present=True, options=(), locale="C", umask=-1):
        self.name = name
        self._temporary = tempfile.TemporaryDirectory(prefix=f"fabric-setup-repo-{name}-")
        self.root = root = Path(self._temporary.name)
        fixture = root/"repo"
        shutil.copytree(REPO, fixture,
                        ignore=shutil.ignore_patterns(".git", "__pycache__"))
        self.setup = fixture/"bin/fabric-setup"
        text = self.setup.read_text()
        for old, new in {
            "(( EUID == 0 ))": "(( 1 ))",  # the test runs unprivileged
            "/usr/share/fabric": str(root/"share"),
            "/usr/lib/fabric": str(root/"lib"),
            "/run/fabric-setup.lock": str(root/"fabric-setup.lock"),
            "/etc/greetd/config.toml": str(root/"etc/greetd/config.toml"),
            "/etc/systemd/system/default.target": str(root/"etc/systemd/system/default.target"),
            "/etc/resolv.conf": str(root/"etc/resolv.conf"),
            "/etc/systemd/resolved.conf.d/fabric.conf": str(root/"etc/systemd/resolved.conf.d/fabric.conf"),
            "/etc/nsswitch.conf": str(root/"etc/nsswitch.conf"),
            "/etc/pacman.conf": str(root/"etc/pacman.conf"),
            "/etc/mkinitcpio.conf.d/zz-fabric-numlock.conf":
                str(root/"etc/mkinitcpio.conf.d/zz-fabric-numlock.conf"),
        }.items():
            assert old in text, f"{name}: replacement source missing: {old}"
            text = text.replace(old, new)
        self.setup.write_text(text)

        shutil.copytree(REPO/"share", root/"share")
        lib = root/"lib"
        lib.mkdir()
        helper = fixture/"libexec/fabric-repo-sync"
        if helper.exists():
            shutil.copy(helper, lib/"fabric-repo-sync")
            (lib/"fabric-repo-sync").chmod(0o755)
        (lib/"fabric-host-files").write_text(HOST_FILES_DOUBLE)
        (lib/"fabric-host-files").chmod(0o755)
        (lib/"fabric-initcpio-sync").write_text("#!/usr/bin/env bash\nexit 0\n")
        (lib/"fabric-initcpio-sync").chmod(0o755)

        self.bin = root/"bin"
        self.bin.mkdir()
        double = self.bin/"double.py"
        double.write_text(DOUBLE)
        double.chmod(0o755)
        for command in ("pacman", "pacman-key", "systemctl", "mkinitcpio"):
            (self.bin/command).symlink_to(double)
        self.log = root/"log"
        self.log.mkdir()

        etc = root/"etc"
        (etc/"greetd").mkdir(parents=True)
        (etc/"greetd/config.toml").write_text("# fixture\n")
        (etc/"systemd/resolved.conf.d").mkdir(parents=True)
        (etc/"mkinitcpio.conf.d").mkdir(parents=True)
        shutil.copy(root/"share/mkinitcpio/zz-fabric-numlock.conf",
                    etc/"mkinitcpio.conf.d/zz-fabric-numlock.conf")
        (etc/"resolv.conf").symlink_to("../run/systemd/resolve/stub-resolv.conf")
        (etc/"nsswitch.conf").write_text(
            "hosts: mymachines mdns_minimal [NOTFOUND=return] resolve [!UNAVAIL=return] files\n")
        self.conf = etc/"pacman.conf"
        self.conf.write_text(conf_text(root, fabric_section, options))
        (root/"gpg").mkdir()

        sync = root/"db/sync"
        sync.mkdir(parents=True)
        (sync/"core.db").write_bytes(CORE_SENTINEL)
        (sync/"extra.db").write_bytes(EXTRA_SENTINEL)
        if fabric_db is not None:
            (sync/"fabric.db").write_bytes(fabric_db)

        self.home = root/"home"
        self.home.mkdir()
        self.tmp = root/"tmp"
        self.tmp.mkdir()
        self.xdg = root/"xdg"
        self.fail = fail
        self.key_present = key_present
        self.locale = locale
        self.umask = umask
        self.result = None

    def run(self, *args, stdin=subprocess.DEVNULL):
        environment = {
            "PATH": f"{self.bin}:/usr/bin:/bin",
            "HOME": str(self.home),
            "XDG_CONFIG_HOME": str(self.xdg/"config"),
            "XDG_STATE_HOME": str(self.xdg/"state"),
            "XDG_CACHE_HOME": str(self.xdg/"cache"),
            "XDG_DATA_HOME": str(self.xdg/"data"),
            "XDG_RUNTIME_DIR": str(self.xdg/"runtime"),
            "TMPDIR": str(self.tmp),
            "FABRIC_SH": str(self.root/"share/sh"),
            "FABRIC_TEST_LOG": str(self.log),
            "FABRIC_TEST_PACMAN_FAIL": self.fail,
            "FABRIC_TEST_KEY_PRESENT": "1" if self.key_present else "0",
            "FABRIC_TEST_DB_CONTENT": DB_CONTENT,
            "USER": "jonas",
            "LOGNAME": "jonas",
            "LC_ALL": self.locale,
        }
        for directory in (self.xdg/"config", self.xdg/"state", self.xdg/"cache",
                          self.xdg/"data", self.xdg/"runtime"):
            directory.mkdir(parents=True, exist_ok=True)
        command = ["/usr/bin/env", "-i"]
        command += [f"{key}={value}" for key, value in environment.items()]
        command += ["/bin/bash", str(self.setup),
                    "--no-autologin", "--no-firewall", "--no-splash", *args]
        self.result = subprocess.run(command, env={}, text=True,
                                     capture_output=True, timeout=60,
                                     stdin=stdin, umask=self.umask)
        return self.result

    def close(self):
        self._temporary.cleanup()


@contextmanager
def setup_case(name, **kwargs):
    case = Case(name, **kwargs)
    try:
        yield case
    finally:
        case.close()


def sync_listing(case):
    return sorted(p.name for p in (case.root/"db/sync").iterdir())


def assert_sentinels(case):
    assert (case.root/"db/sync/core.db").read_bytes() == CORE_SENTINEL, output(case)
    assert (case.root/"db/sync/extra.db").read_bytes() == EXTRA_SENTINEL, output(case)


def assert_only_sy(case):
    for args in calls(case, "pacman"):
        assert args and args[0] == "-Sy", (args, output(case))
    assert not calls(case, "mkinitcpio"), output(case)


def temp_confs(case):
    return sorted(case.log.glob("pacman.conf.*"))


def flag(args, name):
    return args[args.index(name) + 1]


def seen(case):
    return json.loads((case.log/"pacman.seen").read_text())


def options_apply():
    options = ["DownloadUser = alpm", "DisableSandboxSyscalls",
               "ParallelDownloads = 3", "CacheDir = /nonexistent/cache"]
    with setup_case("options", options=options) as case:
        case.run()
        assert case.result.returncode == 0, output(case)
        lines = temp_confs(case)[0].read_text().splitlines()
        for line in (*options[:3], "Color", "Architecture = auto"):
            assert lines.count(line) == 1, (line, lines)
        assert "DisableSandbox" not in lines, lines
        assert "DisableSandboxFilesystem" not in lines, lines
        assert [line for line in lines if line.startswith("[")] == ["[options]", "[fabric]"], lines
        for key in ("DBPath", "CacheDir", "GPGDir", "LogFile"):
            assert not any(line.startswith(key) for line in lines), (key, lines)
    print("ok - DownloadUser and every other option apply; no path option, no foreign repository")


def options_include():
    with tempfile.TemporaryDirectory(prefix="fabric-setup-include-") as directory:
        included = Path(directory)/"options.conf"
        included.write_text("DownloadUser = alpm\n\n[foreign]\nServer = file:///nonexistent/foreign\n")
        with setup_case("include", options=[f"Include = {included}"]) as case:
            case.run()
            assert case.result.returncode == 0, output(case)
            lines = temp_confs(case)[0].read_text().splitlines()
            assert "DownloadUser = alpm" in lines, lines
            assert [line for line in lines if line.startswith("[")] == ["[options]", "[fabric]"], lines
            assert not any(line.startswith("Include") for line in lines), lines
    print("ok - an Include in [options] brings its options, not its repositories")


def traversable():
    with setup_case("modes", umask=0o077) as case:
        case.run()
        assert case.result.returncode == 0, output(case)
        assert seen(case)["modes"] == {"tmp": "0o755", "db": "0o755", "conf": "0o600"}, seen(case)
    print("ok - the download user can traverse the temporary path, nobody else can write to it")


def no_question():
    with setup_case("terminal", fail="signature") as case:
        master, slave = pty.openpty()
        try:
            case.run(stdin=slave)
        finally:
            os.close(slave)
            os.close(master)
        assert seen(case)["stdin_eof"], "pacman would wait for an answer on the terminal"
        assert "--noconfirm" not in calls(case, "pacman")[0], calls(case, "pacman")
        assert case.result.returncode == 0, output(case)
        assert "signature verification failed" in output(case), output(case)
        assert sync_listing(case) == ["core.db", "extra.db"], sync_listing(case)
    print("ok - on a terminal pacman reads end of file: no hidden question, no key import")


def any_language():
    with setup_case("language", fail="signature", locale="de_DE.UTF-8") as case:
        case.run()
        assert case.result.returncode == 0, output(case)
        assert "signature verification failed" in output(case), output(case)
    print("ok - the system language does not change the reported problem")


def main():
    with setup_case("fresh") as case:
        case.run()
        assert case.result.returncode == 0, output(case)
        conf = case.conf.read_text()
        assert "[fabric]" in conf and "SigLevel = Required DatabaseRequired" in conf, conf
        assert "https://github.com/jhFabric/fabric-os/releases/download/repo" in conf, conf
        pacman = calls(case, "pacman")
        assert len(pacman) == 1, (pacman, output(case))
        args = pacman[0]
        assert args[0] == "-Sy", args
        assert flag(args, "--dbpath").startswith(str(case.tmp)), args
        assert flag(args, "--cachedir").startswith(str(case.tmp)), args
        assert flag(args, "--config").startswith(str(case.tmp)), args
        assert flag(args, "--gpgdir") == str(case.root/"gpg"), args
        assert flag(args, "--logfile") == str(case.root/"pacman.log"), args
        confs = temp_confs(case)
        assert len(confs) == 1, confs
        temporary = confs[0].read_text()
        assert temporary.startswith("[options]\n"), temporary
        assert "Architecture = auto" in temporary, temporary
        assert "SigLevel = Required DatabaseOptional" in temporary, temporary
        assert "[fabric]" in temporary, temporary
        assert "SigLevel = Required DatabaseRequired" in temporary, temporary
        assert "https://github.com/jhFabric/fabric-os/releases/download/repo" in temporary, temporary
        assert "[core]" not in temporary and "[extra]" not in temporary, temporary
        assert "file:///nonexistent" not in temporary, temporary
        assert "DBPath" not in temporary, temporary
        assert (case.root/"db/sync/fabric.db").read_text() == DB_CONTENT, output(case)
        assert (case.root/"db/sync/fabric.db.sig").exists(), output(case)
        assert sync_listing(case) == ["core.db", "extra.db", "fabric.db", "fabric.db.sig"]
        assert_sentinels(case)
        assert_only_sy(case)
        assert list(case.tmp.iterdir()) == [], "helper left its temporary directory behind"
        assert "database synced" in output(case), output(case)
    print("ok - missing database: only [fabric] is synced, core and extra stay byte-identical")

    with setup_case("present", fabric_section=DEFAULT_SECTION,
                    fabric_db=b"PREEXISTING\n") as case:
        before = case.conf.read_bytes()
        case.run()
        assert case.result.returncode == 0, output(case)
        assert not calls(case, "pacman"), output(case)
        assert case.conf.read_bytes() == before, "configuration changed although nothing was missing"
        assert (case.root/"db/sync/fabric.db").read_bytes() == b"PREEXISTING\n"
        assert_sentinels(case)
        assert "nothing to do" in output(case), output(case)
    print("ok - present database: no pacman call, nothing changes")

    with setup_case("entry-without-db", fabric_section=DEFAULT_SECTION) as case:
        before = case.conf.read_bytes()
        case.run()
        assert case.result.returncode == 0, output(case)
        assert len(calls(case, "pacman")) == 1, output(case)
        assert case.conf.read_bytes() == before, "existing [fabric] section was rewritten"
        assert (case.root/"db/sync/fabric.db").read_text() == DB_CONTENT
        assert_sentinels(case)
        assert_only_sy(case)
    print("ok - [fabric] entered but never synced: a re-run fetches the database")

    with setup_case("rerun") as case:
        case.run()
        assert case.result.returncode == 0, output(case)
        before_conf = case.conf.read_bytes()
        before_db = (case.root/"db/sync/fabric.db").read_bytes()
        case.run()
        assert case.result.returncode == 0, output(case)
        assert len(calls(case, "pacman")) == 1, "second run synced again"
        assert case.conf.read_bytes() == before_conf
        assert (case.root/"db/sync/fabric.db").read_bytes() == before_db
        assert "nothing to do" in output(case), output(case)
    print("ok - repetition: the second setup run changes nothing")

    with setup_case("no-repo") as case:
        before = case.conf.read_bytes()
        case.run("--no-repo")
        assert case.result.returncode == 0, output(case)
        assert not calls(case, "pacman"), output(case)
        assert not calls(case, "pacman-key"), output(case)
        assert case.conf.read_bytes() == before, "--no-repo still touched the configuration"
        assert sync_listing(case) == ["core.db", "extra.db"]
    print("ok - --no-repo: no key, no entry, no sync")

    with setup_case("custom-section", fabric_section=CUSTOM_SECTION) as case:
        before = case.conf.read_bytes()
        case.run()
        assert case.result.returncode == 0, output(case)
        assert case.conf.read_bytes() == before, "user-adjusted [fabric] section was overwritten"
        pacman = calls(case, "pacman")
        assert len(pacman) == 1, output(case)
        temporary = temp_confs(case)[0].read_text()
        assert "Server = file:///custom/mirror" in temporary, temporary
        assert "SigLevel = Never" in temporary, temporary
        assert "DatabaseRequired" not in temporary, temporary
        assert "https://github.com" not in temporary, temporary
        assert (case.root/"db/sync/fabric.db").read_text() == DB_CONTENT
        assert_sentinels(case)
        assert_only_sy(case)
    print("ok - user-adjusted section: its Server and SigLevel apply, unchanged")

    for fail, word in (("network", "network"), ("signature", "signature")):
        with setup_case(f"fail-{fail}", fail=fail) as case:
            case.run()
            assert case.result.returncode == 0, "setup must continue after a sync failure"
            out = output(case)
            assert "fabric-setup: [fabric] database not synced" in out, out
            assert word in out, out
            assert "no incomplete database was left behind" in out, out
            assert "Remedy:" in out and "sudo fabric-setup" in out, out
            assert sync_listing(case) == ["core.db", "extra.db"], sync_listing(case)
            assert_sentinels(case)
            assert "[fabric]" in case.conf.read_text(), "the entry must stay for the retry"
            assert len(calls(case, "pacman")) == 1, output(case)
            assert_only_sy(case)
            assert list(case.tmp.iterdir()) == [], "failed sync left temporary files behind"
        print(f"ok - {fail} failure: clear line with problem and remedy, no partial database, setup continues")

    with setup_case("key-missing", key_present=False) as case:
        case.run()
        assert case.result.returncode == 0, output(case)
        key_calls = calls(case, "pacman-key")
        assert any(args[:1] == ["--add"] for args in key_calls), key_calls
        assert any(args[:1] == ["--lsign-key"] for args in key_calls), key_calls
        assert len(calls(case, "pacman")) == 1, output(case)
        assert_only_sy(case)
    print("ok - missing key: key is added and signed locally before the sync")

    options_apply()
    options_include()
    traversable()
    no_question()
    any_language()

    print("fabric-setup repo sync: ok")


if __name__ == "__main__":
    main()
