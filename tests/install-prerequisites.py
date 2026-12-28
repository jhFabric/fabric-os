#!/usr/bin/python3
"""Exercise installer prerequisites without host packages, privileges or buses."""
from contextlib import contextmanager
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
from types import SimpleNamespace

REPO = Path(__file__).resolve().parent.parent
JQ = shutil.which("jq")
TOOLS = ("bash", "awk", "sed", "grep", "basename", "dirname", "realpath",
         "readlink", "mktemp", "rm", "sort", "head")
DOUBLE = r'''#!/usr/bin/python3
import json
import os
from pathlib import Path
import sys

name = Path(sys.argv[0]).name
args = sys.argv[1:]
log = Path(os.environ["FABRIC_TEST_LOG"])
log.mkdir(parents=True, exist_ok=True)
with (log/(name + ".calls")).open("a") as out:
    out.write(json.dumps(args) + "\n")
bin_dir = Path(os.environ["FABRIC_TEST_BIN"])
tools = Path(os.environ["FABRIC_TEST_TOOLS"])

if name == "sudo":
    if args and args[0] == "pacman":
        target = bin_dir/"pacman"
        os.execv(str(target), [str(target), *args[1:]])
    if args and args[0] == "test":
        sys.exit(1)  # Skip every legacy absolute path; never remove one.
    sys.exit(99)

if name == "pacman":
    if not args:
        sys.exit(2)
    operation = args[0]
    if operation == "-Qq":
        print(Path(os.environ["FABRIC_TEST_PACKAGES"]).read_text(), end="")
        sys.exit(0)
    if operation == "-Qqo":
        sys.exit(1)
    if operation == "-T":
        missing = os.environ["FABRIC_TEST_MISSING_DEPS"]
        if missing:
            print(missing.replace(" ", "\n"))
            sys.exit(1)
        sys.exit(0)
    if operation == "-S":
        if "jq" in args[1:]:
            if os.environ["FABRIC_TEST_FAIL_JQ"] == "1":
                sys.exit(1)
            target = tools/"jq"
            if not os.path.lexists(target):
                target.symlink_to(os.environ["FABRIC_TEST_JQ"])
        sys.exit(0)
    sys.exit(99)  # No -U, -R, -Sy or unknown operation is permitted.

if name == "makepkg":
    if "--printsrcinfo" in args:
        print("\tdepends = bash")
    sys.exit(0)

if name == "git":
    if args and args[0] == "clone":
        os.makedirs(args[-1], exist_ok=True)
    sys.exit(0)

if name == "yay":
    if args and args[0] == "-V":
        print("yay fixture")
    sys.exit(0)

if name == "build.sh":
    sys.exit(86)  # Successful selection stops here, before pacman -U.

sys.exit(99)  # Unexpected real session, build or system tool access.
'''


def calls(case, name):
    path = case.log/(name + ".calls")
    if not path.exists():
        return []
    return [json.loads(line) for line in path.read_text().splitlines()]


def output(case):
    return case.result.stdout + case.result.stderr


def assert_build(case):
    assert case.result.returncode == 86, output(case)
    assert calls(case, "build.sh"), output(case)
    assert all(not args or args[0] != "-U" for args in calls(case, "pacman"))


def assert_abort(case, message):
    assert case.result.returncode not in (0, 86), output(case)
    assert message in output(case), output(case)
    assert not calls(case, "build.sh"), output(case)
    assert not calls(case, "makepkg"), output(case)
    assert all(not args or args[0] != "-U" for args in calls(case, "pacman"))


def assert_selection(case):
    core, optional = [], []
    for manifest in sorted((case.fixture/"plugins").glob("*/plugin.json")):
        data = json.loads(manifest.read_text())
        target = core if data.get("tier", "addon") == "core" else optional
        target.append(data["id"])
    assert len(core) == 19 and len(optional) == 4, (core, optional)
    lines = case.result.stdout.splitlines()
    plugin_line = next(line for line in lines if line.startswith("  plugins: "))
    actual = plugin_line.removeprefix("  plugins: ").split()
    assert sorted(actual) == sorted(core), (actual, core, output(case))
    new_line = next(line for line in lines if line.startswith("  new, not installed: "))
    actual_new = new_line.removeprefix("  new, not installed: ").split(" (add with ", 1)[0].split()
    assert sorted(actual_new) == sorted(optional), (actual_new, optional, output(case))


def jq_transactions(case):
    return [args for args in calls(case, "pacman")
            if args and args[0] == "-S" and "jq" in args[1:]]


def assert_no_sy(case):
    assert all(not args or args[0] != "-Sy" for args in calls(case, "pacman"))


@contextmanager
def installer_case(name, *, with_yay, with_jq, packages=(), args=(), fail_jq=False,
                   missing_deps=(), mutate=None):
    with tempfile.TemporaryDirectory(prefix=f"fabric-{name}-") as temporary:
        root = Path(temporary)
        fixture = root/"repo"
        shutil.copytree(REPO, fixture, ignore=shutil.ignore_patterns(".git"))
        installer = fixture/"install.sh"
        text = installer.read_text()
        text = text.replace("/etc/arch-release", str(root/"arch-release"))
        text = text.replace("/var/lib/fabric/plugin-delivery.json",
                            str(root/"plugin-delivery.json"))
        text = text.replace("/usr/lib/fabric/fabric-delivery", str(root/"fabric-delivery"))
        installer.write_text(text)
        (root/"arch-release").touch()
        if mutate:
            mutate(fixture)

        bin_dir, tools, log = root/"bin", root/"tools", root/"log"
        for directory in (bin_dir, tools, log):
            directory.mkdir()
        double = bin_dir/"double.py"
        double.write_text(DOUBLE)
        double.chmod(0o755)
        for command in ("pacman", "sudo", "makepkg", "git", "make", "findmnt", "lsblk",
                        "fabric-user-init", "fabric-quickshell-rebuild",
                        "fabric-shell-restart", "hyprctl", "timeout"):
            (bin_dir/command).symlink_to(double)
        if with_yay:
            (bin_dir/"yay").symlink_to(double)
        build_double = fixture/"pkg/build.sh"
        build_double.write_text(DOUBLE)
        build_double.chmod(0o755)
        for tool in TOOLS:
            source = shutil.which(tool)
            assert source, tool
            (tools/tool).symlink_to(source)
        if with_jq:
            assert JQ
            (tools/"jq").symlink_to(JQ)

        packages_file = root/"packages"
        packages_file.write_text("".join(package + "\n" for package in packages))
        home = root/"home"
        xdg = {name: root/"xdg"/name for name in
               ("config", "state", "data", "cache", "runtime")}
        for directory in (home, *xdg.values(), root/"tmp"):
            directory.mkdir(parents=True)
        environment = {
            "PATH": f"{bin_dir}:{tools}",
            "HOME": str(home),
            "XDG_CONFIG_HOME": str(xdg["config"]),
            "XDG_STATE_HOME": str(xdg["state"]),
            "XDG_DATA_HOME": str(xdg["data"]),
            "XDG_CACHE_HOME": str(xdg["cache"]),
            "XDG_RUNTIME_DIR": str(xdg["runtime"]),
            "TMPDIR": str(root/"tmp"),
            "FABRIC_SH": str(fixture/"share/sh"),
            "FABRIC_CONFIG": str(root/"fabric/config"),
            "FABRIC_STATE": str(root/"fabric/state"),
            "FABRIC_CACHE": str(root/"fabric/cache"),
            "FABRIC_RUNTIME": str(xdg["runtime"]),
            "FABRIC_PLUGIN_SYSTEM": str(root/"plugin-system"),
            "FABRIC_PLUGIN_INDEX": str(root/"index.json"),
            "FABRIC_DELIVERY": str(root/"fabric-delivery"),
            "FABRIC_TEST_BIN": str(bin_dir),
            "FABRIC_TEST_TOOLS": str(tools),
            "FABRIC_TEST_LOG": str(log),
            "FABRIC_TEST_PACKAGES": str(packages_file),
            "FABRIC_TEST_FAIL_JQ": "1" if fail_jq else "0",
            "FABRIC_TEST_MISSING_DEPS": " ".join(missing_deps),
            "FABRIC_TEST_JQ": JQ or "",
            "USER": "jonas",
            "LOGNAME": "jonas",
            "LC_ALL": "C",
        }
        command = ["/usr/bin/env", "-i"]
        command += [f"{key}={value}" for key, value in environment.items()]
        command += ["/bin/bash", str(installer), *args]
        result = subprocess.run(command, env={}, text=True, capture_output=True, timeout=30)
        yield SimpleNamespace(result=result, fixture=fixture, log=log, root=root)


def edit_manifest(fixture, plugin, edit):
    path = fixture/"plugins"/plugin/"plugin.json"
    data = json.loads(path.read_text())
    edit(data)
    path.write_text(json.dumps(data))


def main():
    assert JQ, "jq is required by the test runner and by make check"
    with installer_case("missing-without-yay", with_yay=False, with_jq=False,
                        args=("--no-autologin", "--yes")) as case:
        assert_build(case)
        assert_selection(case)
        transaction = jq_transactions(case)
        assert len(transaction) == 1 and "--asdeps" in transaction[0]
        assert "--noconfirm" in transaction[0]
        assert any("base-devel" in args for args in calls(case, "pacman"))
        assert_no_sy(case)
    print("ok - missing jq without yay is provided before 22 core plugins")

    with installer_case("missing-with-yay", with_yay=True, with_jq=False,
                        args=("--no-autologin",)) as case:
        assert_build(case)
        assert_selection(case)
        transaction = jq_transactions(case)
        assert len(transaction) == 1 and "--asdeps" in transaction[0]
        assert "--noconfirm" not in transaction[0]
        assert not calls(case, "git")
        assert_no_sy(case)
    print("ok - missing jq with yay is provided without --yes and without bootstrap")

    with installer_case("jq-present", with_yay=True, with_jq=True,
                        args=("--no-autologin", "--yes")) as case:
        assert_build(case)
        assert_selection(case)
        assert not jq_transactions(case)
        assert_no_sy(case)
    print("ok - existing jq causes no package transaction")

    with installer_case("provision-fails", with_yay=True, with_jq=False, fail_jq=True,
                        args=("--no-autologin", "--yes")) as case:
        assert_abort(case, "cannot provide jq")
    print("ok - failed jq provisioning aborts before build and installation")

    def malformed(fixture):
        (fixture/"plugins/browser/plugin.json").write_text("{")
    with installer_case("malformed", with_yay=True, with_jq=True,
                        args=("--no-autologin",), mutate=malformed) as case:
        assert_abort(case, "invalid plugin manifest")
    print("ok - malformed manifest aborts clearly before build and installation")

    def unreadable(fixture):
        path = fixture/"plugins/browser/plugin.json"
        path.unlink()
        path.symlink_to(fixture/"missing-manifest.json")
    with installer_case("unreadable", with_yay=True, with_jq=True,
                        args=("--no-autologin",), mutate=unreadable) as case:
        assert_abort(case, "cannot read plugin manifest")
    print("ok - unreadable manifest aborts clearly before build and installation")

    def bad_renamed_from(fixture):
        edit_manifest(fixture, "agents", lambda data: data.__setitem__("renamedFrom", "claude"))
    with installer_case("bad-renamed-from", with_yay=True, with_jq=True,
                        packages=("fabric-os", "fabric-plugin-browser"),
                        args=("--update", "--plugins", "browser", "--yes"),
                        mutate=bad_renamed_from) as case:
        assert_abort(case, "invalid plugin manifest")
    print("ok - invalid renamedFrom aborts before the update build")

    def bad_requires(fixture):
        edit_manifest(fixture, "webapps", lambda data: data.__setitem__("requires", "browser"))
    with installer_case("bad-requires", with_yay=True, with_jq=True,
                        args=("--no-autologin",), mutate=bad_requires) as case:
        assert_abort(case, "invalid plugin manifest")
    print("ok - invalid requires aborts before dependency resolution")

    def bad_depends(fixture):
        edit_manifest(fixture, "browser",
                      lambda data: data["package"].__setitem__("depends", "firefox"))
    with installer_case("bad-depends", with_yay=True, with_jq=True,
                        args=("--no-autologin",), mutate=bad_depends) as case:
        assert_abort(case, "invalid plugin manifest")
    print("ok - invalid package.depends aborts before dependency resolution")

    def unknown_requirement(fixture):
        edit_manifest(fixture, "webapps", lambda data: data.__setitem__("requires", ["missing"]))
    with installer_case("unknown-requirement", with_yay=True, with_jq=True,
                        args=("--no-autologin",), mutate=unknown_requirement) as case:
        assert_abort(case, "requires unknown plugin missing")
    print("ok - unknown requirement aborts before dependency resolution")

    def bad_rename_link(fixture):
        edit_manifest(fixture, "agents", lambda data: data["package"].__setitem__("replaces", []))
    with installer_case("bad-rename-link", with_yay=True, with_jq=True,
                        args=("--no-autologin",), mutate=bad_rename_link) as case:
        assert_abort(case, "invalid plugin rename metadata")
    print("ok - inconsistent rename metadata aborts before build and installation")

    with installer_case("update", with_yay=True, with_jq=False,
                        packages=("fabric-os", "fabric-plugin-browser"),
                        args=("--update", "--plugins", "browser", "--yes")) as case:
        assert_build(case)
        transaction = jq_transactions(case)
        assert len(transaction) == 1 and "--asdeps" in transaction[0]
        assert "--noconfirm" in transaction[0]
        assert calls(case, "build.sh")[0][-1] == "browser"
        assert_no_sy(case)
    print("ok - --update provides jq before renamedFrom and dependency handling")

    def nothing_pending(fixture):
        (fixture/"bin/fabric-plugin").write_text("#!/bin/sh\nexit 1\n")
        installer = fixture/"install.sh"
        installer.write_text(installer.read_text().replace('make -s -C "$REPO" plugin-index', ": plugin-index"))
    with installer_case("became-core", with_yay=True, with_jq=True,
                        packages=("fabric-os", "fabric-plugin-browser", "fabric-plugin-crash"),
                        args=("--update", "--yes"), mutate=nothing_pending) as case:
        assert_build(case)
        built = calls(case, "build.sh")[0]
        assert "browser" in built and "crash" not in built, built
    print("ok - --update leaves out a plugin that became part of the core")

    with installer_case("dependencies", with_yay=False, with_jq=True,
                        missing_deps=("fzf", "foot"),
                        args=("--no-autologin", "--yes")) as case:
        assert_build(case)
        transaction = [args for args in calls(case, "pacman") if args[0] == "-S" and "fzf" in args]
        assert len(transaction) == 1, output(case)
        assert {"--needed", "--asdeps", "foot"} <= set(transaction[0]), output(case)
        assert not calls(case, "git") and not calls(case, "yay"), output(case)
        assert_no_sy(case)
    print("ok - dependencies come from the repositories, nothing from the AUR")
    print("installer prerequisites: ok")


if __name__ == "__main__":
    main()
