#!/usr/bin/python3
"""fabric-setup's modules with doubles only: recording an older setup, conflicts,
a service switched off by hand, and the way back. No root, no real /etc."""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("setup_repo", Path(__file__).with_name("fabric-setup-repo.py"))
repo = importlib.util.module_from_spec(spec)
spec.loader.exec_module(repo)

# Units are files: units/NAME says enabled or disabled; a unit without one is
# not installed.
SYSTEMCTL = '''#!/usr/bin/env bash
units=@ROOT@/units command= names=()
for a; do case $a in -*) ;; *) if [[ -z $command ]]; then command=$a; else names+=("$a"); fi ;; esac; done
case $command in
  cat) [[ -e $units/${names[0]} ]] ;;
  is-enabled) s=$(cat "$units/${names[0]}" 2>/dev/null) || exit 1
              [[ " $* " == *" -q "* ]] || echo "$s"; [[ $s == enabled ]] ;;
  is-active) exit 1 ;;
  mask) for n in "${names[@]}"; do echo masked >"$units/$n"; done ;;
  unmask) for n in "${names[@]}"; do echo disabled >"$units/$n"; done ;;
  enable|disable) for n in "${names[@]}"; do echo "${command}d" >"$units/$n"; done ;;
  get-default) cat "$units/default" ;;
  set-default) echo "${names[0]}" >"$units/default" ;;
esac
'''


def prepare(case, units, fabric_greetd=False):
    double = case.bin/"systemctl"
    double.unlink()
    double.write_text(SYSTEMCTL.replace("@ROOT@", str(case.root)))
    double.chmod(0o755)
    folder = case.root/"units"
    folder.mkdir()
    (folder/"default").write_text("multi-user.target\n")
    for name, state in units.items():
        (folder/name).write_text(state + "\n")
    greeter = case.root/"lib/fabric-greeter"
    greeter.write_text("#!/bin/sh\n")
    greeter.chmod(0o755)
    etc = case.root/"etc"
    (etc/"mkinitcpio.conf").write_text("HOOKS=(base udev block encrypt filesystems)\n")
    (etc/"systemd/system").mkdir(parents=True)
    if fabric_greetd:
        (etc/"greetd/config.toml").write_text(
            '# Fabric OS :: greetd\n[default_session]\ncommand = "/usr/lib/fabric/fabric-greeter"\nuser = "greeter"\n')
        (etc/"systemd/system/display-manager.service").symlink_to("/usr/lib/systemd/system/greetd.service")


def state(case):
    result = {}
    for top in ("etc", "units"):
        for path in sorted((case.root/top).rglob("*")):
            if path.is_symlink():
                result[str(path)] = path.readlink()
            elif path.is_file():
                result[str(path)] = path.read_bytes()
    return result


def setup(case, *args):
    """Case.run passes the options of a plain run; a command goes without."""
    text = case.setup.read_text()
    case.setup.write_text(text.replace("command=run autologin", 'while [[ ${1:-} == --no-* ]]; do shift; done\ncommand=run autologin', 1)
                          if args and "while [[ ${1:-} == --no-* ]]" not in text else text)
    case.run(*args)
    case.setup.write_text(text)
    return repo.output(case)


UNITS = {"greetd.service": "disabled", "systemd-resolved.service": "disabled",
         "fabric-hardware.service": "disabled",
         "power-profiles-daemon.service": "disabled", "fstrim.timer": "enabled"}

# pacman's colours and progress bar: set once, and back to the byte.
for start in ("#Color\n", "", "Color\n", "Color\nILoveCandy\n", "#Color\nILoveCandy\n"):
    with repo.setup_case("look") as case:
        prepare(case, {})
        text = case.conf.read_text().replace("Color\nILoveCandy\n", start).replace("[core]\n", "[core]\n#Color\n")
        case.conf.write_text(text)
        for _ in range(2):
            setup(case, "apply", "repo")
            assert case.result.returncode == 0, repo.output(case)
            options, rest = case.conf.read_text().split("[core]", 1)
            assert [options.splitlines().count(w) for w in ("Color", "ILoveCandy", "#Color")] == [1, 1, 0], (start, options)
            assert rest.startswith("\n#Color\n"), rest
        setup(case, "revert", "repo")
        assert case.conf.read_text() == text, (start, case.conf.read_text())
print("ok - pacman: colours and progress bar, and the file as it was")

# Beside another power manager the daemon is masked, and only what was masked here goes back.
with repo.setup_case("power") as case:
    prepare(case, UNITS | {"tlp.service": "enabled"})
    daemon = case.root/"units/power-profiles-daemon.service"
    out = setup(case)
    assert case.result.returncode == 0, out
    assert daemon.read_text() == "masked\n" and "tlp manages the power" in out, out
    setup(case)
    assert daemon.read_text() == "masked\n"
    (case.root/"units/tlp.service").write_text("disabled\n")
    out = setup(case, "apply", "power")
    assert daemon.read_text() == "enabled\n", out
with repo.setup_case("power-back") as case:
    prepare(case, UNITS | {"tlp.service": "enabled"})
    daemon = case.root/"units/power-profiles-daemon.service"
    setup(case)
    out = setup(case, "revert", "--all")
    assert daemon.read_text() == "disabled\n", out
    daemon.write_text("masked\n")
    setup(case)
    out = setup(case, "revert", "--all")
    assert daemon.read_text() == "masked\n", out
print("ok - beside another power manager the daemon is masked, and back")

with repo.setup_case("round") as case:
    prepare(case, UNITS)
    before = state(case)
    out = setup(case)
    assert case.result.returncode == 0, out
    after = state(case)
    assert after[str(case.root/"units/greetd.service")] == b"enabled\n", out
    assert after[str(case.root/"units/default")] == b"graphical.target\n", out
    assert "[fabric]" in case.conf.read_text(), out
    assert "network" in out.split("Not switched on:")[1].splitlines()[0], out
    setup(case)
    assert state(case) == after, "a second run changed something"
    (case.root/"units/power-profiles-daemon.service").write_text("disabled\n")
    out = setup(case)
    assert "switched off since, left off" in out, out
    assert (case.root/"units/power-profiles-daemon.service").read_text() == "disabled\n"
    out = setup(case, "apply", "power")
    assert (case.root/"units/power-profiles-daemon.service").read_text() == "enabled\n", out
    out = setup(case, "revert", "--all")
    assert case.result.returncode == 0, out
    assert state(case) == before, (out, {k for k in before if state(case).get(k) != before[k]})
    assert not (case.root/"state").exists()
print("ok - set up, repeated, switched off by hand, undone: as before")

with repo.setup_case("testing") as case:
    prepare(case, UNITS)
    out = setup(case, "apply", "testing")
    assert case.result.returncode == 1 and "needs the module repo" in out, out
    setup(case)
    released = case.conf.read_text()
    assert "fabric-testing" not in released, "testing is a choice"
    out = setup(case, "apply", "testing")
    assert case.result.returncode == 0, out
    text = case.conf.read_text()
    assert text.index("[fabric-testing]") < text.index("[fabric]"), text
    assert "releases/download/testing" in text and text.count("Required DatabaseRequired") == 2, text
    setup(case)
    assert case.conf.read_text() == text, "a second run changed the repositories"
    out = setup(case, "revert", "testing")
    assert case.conf.read_text() == released, out
    setup(case, "apply", "testing")
    out = setup(case, "revert", "repo")
    assert "[fabric" not in case.conf.read_text(), out
print("ok - the testing repository: a choice, first in line, gone with the repository")

with repo.setup_case("changed") as case:
    prepare(case, UNITS)
    setup(case)
    config = case.root/"etc/greetd/config.toml"
    config.write_text("# mine\n")
    out = setup(case, "revert", "greeter")
    assert config.read_text() == "# mine\n" and "changed since" in out, out
print("ok - undo leaves a file alone that was changed since")

with repo.setup_case("conflict") as case:
    prepare(case, UNITS)
    link = case.root/"etc/systemd/system/display-manager.service"
    link.symlink_to("/usr/lib/systemd/system/sddm.service")
    config = (case.root/"etc/greetd/config.toml").read_bytes()
    out = setup(case)
    assert case.result.returncode == 0 and "sddm is the login screen" in out, out
    assert (case.root/"etc/greetd/config.toml").read_bytes() == config
    assert (case.root/"units/greetd.service").read_text() == "disabled\n"
    out = setup(case, "apply", "greeter")
    assert case.result.returncode == 1 and "not switched on" in out, out
print("ok - another display manager keeps its place")

with repo.setup_case("recorded", fabric_section=repo.DEFAULT_SECTION) as case:
    prepare(case, {**UNITS, "greetd.service": "enabled", "fabric-hardware.service": "enabled"}, fabric_greetd=True)
    before = state(case)
    out = setup(case, "adopt")
    assert state(case) == before, "recording changed the machine"
    assert "repo greeter services" in out, out
    setup(case)
    assert (case.root/"units/power-profiles-daemon.service").read_text() == "disabled\n", \
        "a recorded machine got a module it had not"
    out = setup(case, "revert", "services")
    assert (case.root/"units/fstrim.timer").read_text() == "enabled\n" and "left on" in out, out
print("ok - an older setup is recorded without a change")

with repo.setup_case("carried", fabric_section=repo.DEFAULT_SECTION) as case:
    # The package's upgrade script on a machine whose setup was never recorded:
    # what the package held until r368 has to be there afterwards.
    prepare(case, {**UNITS, "greetd.service": "enabled", "fabric-hardware.service": "enabled"}, fabric_greetd=True)
    etc = case.root/"etc"
    (etc/"mkinitcpio.conf.d/zz-fabric-plymouth.conf").write_text("# splash\n")
    before = state(case)
    out = setup(case, "carry")
    assert case.result.returncode == 0, out
    new = {str(Path(k).relative_to(etc)) for k in state(case).keys() - before.keys()}
    assert new == {"sudoers.d/21-fabric-plymouth-theme", "systemd/logind.conf.d/10-fabric-power-key.conf",
                   "systemd/logind.conf.d/20-fabric-lid-on-power.conf"}, (new, out)
    assert all(state(case)[k] == v for k, v in before.items()), "the hand-over changed something else"
print("ok - an update hands the packaged rules to an unrecorded setup")
