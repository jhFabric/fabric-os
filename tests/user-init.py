#!/usr/bin/python3
"""What fabric-user-init sets up in a home folder: terminal, icons, silence, keyring.

Every case has a home of its own in a temporary folder and a complete
environment that names it; the real home, settings and keyring are never used."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
LINE = "/usr/share/fabric/bash/bashrc  # Fabric OS"
KEYS = ("interface.icon-theme", "sound.event-sounds")
STUBS = {
    "findmnt": 'echo "/dev/x[/@home]"',
    "lsblk": 'cat "$T/disk"',
    "gsettings": 'f="$T/settings/$2.$3"; case $1 in get) cat "$f";; set) echo "$4" >"$f";; reset) echo default >"$f";; esac',
    "fabric-plugin": "exit 0",
    "fabric-theme": 'echo "fabric-theme $*" >>"$T/log"',
    "fabric-host-files": '[[ $1 == put && ! -e "$T/broken" ]] && cat "$2" >"$3"',
    **{c: 'echo "${0##*/} $*" >>"$T/log"; exit 1' for c in
       ("fabric-ipc", "hyprctl", "notify-send", "systemctl", "setsid", "pkill")},
}


class UserInit(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="fabric-user-init-")
        self.addCleanup(tmp.cleanup)
        self.t = t = Path(tmp.name)
        self.home, self.settings = t/"home", t/"settings"
        self.state, self.keyrings = self.home/".local/state/fabric", self.home/".local/share/keyrings"
        for d in (t/"bin", t/"skel", t/"icons/Yaru-prussiangreen", self.settings, self.state):
            d.mkdir(parents=True)
        for name, body in STUBS.items():
            (t/"bin"/name).write_text("#!/bin/bash\n" + body + "\n")
            (t/"bin"/name).chmod(0o755)
        (t/"skel/.bashrc").write_text("# skel\n")
        (t/"log").touch()
        for key, value in zip(KEYS, ("'Adwaita'", "true")):
            (self.settings/f"org.gnome.desktop.{key}").write_text(value + "\n")
        self.disk("crypt")
        self.env = dict(T=str(t), HOME=str(self.home), LC_ALL="C.UTF-8", FABRIC_SH=str(REPO/"share/sh"),
                        FABRIC_LIB=str(t/"bin"), FABRIC_SKEL=str(t/"skel"), FABRIC_ICONS=str(t/"icons"),
                        PATH=f"{t/'bin'}:{REPO/'bin'}:/usr/bin")

    def disk(self, kind):
        (self.t/"disk").write_text(kind + "\n")

    def look(self):
        return [(self.settings/f"org.gnome.desktop.{k}").read_text() for k in KEYS]

    def run_(self, *args):
        return subprocess.run(args, env=self.env, cwd=self.home, text=True, capture_output=True, timeout=30)

    def init(self, *args):
        p = self.run_(REPO/"bin/fabric-user-init", *args)
        self.assertEqual(p.returncode, 0, p.stderr)

    def done(self):
        return (self.state/"user-init").read_text().split()

    def test_a_new_user(self):
        for args in ((), ("--login",)):
            self.init(*args)
            rc = (self.home/".bashrc").read_text()
            self.assertEqual(rc.count(LINE), 1)
            self.assertIn("# skel", rc)
            self.assertIn("Yaru-prussiangreen", self.look()[0])
            self.assertEqual(self.look()[1], "false\n")
            self.assertEqual(self.keyrings.stat().st_mode & 0o777, 0o700)
            self.assertEqual((self.keyrings/"Default_keyring.keyring").stat().st_mode & 0o777, 0o600)
            self.assertEqual((self.keyrings/"default").read_text(), "Default_keyring\n")
            self.assertEqual(self.done().count("silent"), 1)
            # Each run rebuilds the boot image in the background.
            self.assertEqual((self.t/"log").read_text().count("fabric-theme apply"), 1)
            (self.home/".config/fabric").mkdir(parents=True, exist_ok=True)
            (self.home/".config/fabric/palette.yaml").touch()

    def test_own_lines_stay_and_the_line_goes_back(self):
        rc = self.home/".bashrc"
        rc.write_text("alias mine=true\n")
        self.init()
        self.assertIn("alias mine", rc.read_text())
        self.assertIn(LINE, rc.read_text())
        self.init("--remove")
        self.assertIn("alias mine", rc.read_text())
        self.assertNotIn(LINE, rc.read_text())
        self.assertTrue((self.keyrings/"default").exists())

    def test_without_an_encrypted_disk(self):
        self.disk("part")
        self.init()
        self.assertFalse(self.keyrings.exists())
        self.assertIn(LINE, (self.home/".bashrc").read_text())

    def test_what_belongs_to_somebody_is_left_alone(self):
        self.keyrings.mkdir(parents=True)
        (self.keyrings/"default").write_text("mine\n")
        (self.home/"dots").write_text("# dots\n")
        (self.home/".bashrc").symlink_to(self.home/"dots")
        icons = self.settings/"org.gnome.desktop.interface.icon-theme"
        icons.write_text("'Papirus'\n")
        self.init()
        self.assertEqual((self.keyrings/"default").read_text(), "mine\n")
        self.assertEqual((self.home/"dots").read_text(), "# dots\n")
        self.assertTrue((self.home/".bashrc").is_symlink())
        self.assertEqual(icons.read_text(), "'Papirus'\n")

    def test_a_failed_write_keeps_the_file(self):
        (self.home/".bashrc").write_text("mine\n")
        (self.t/"broken").touch()
        self.init()
        self.assertEqual((self.home/".bashrc").read_text(), "mine\n")

    def test_the_old_questions_go(self):
        (self.state/"user-init").write_text("choices-open\n")
        (self.state/"welcome").write_text("look off\n")
        self.init("--login")
        self.assertNotIn("choices-open", self.done())
        self.assertFalse((self.state/"welcome").exists())
        self.assertIn(LINE, (self.home/".bashrc").read_text())

    def test_later_choices_stay(self):
        self.init()
        for key, value in zip(KEYS, ("'Papirus'", "true")):
            (self.settings/f"org.gnome.desktop.{key}").write_text(value + "\n")
        self.init("--login")
        self.assertEqual(self.look(), ["'Papirus'\n", "true\n"])


if __name__ == "__main__":
    unittest.main()
