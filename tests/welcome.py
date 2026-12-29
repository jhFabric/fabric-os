#!/usr/bin/python3
"""fabric-welcome and its place in fabric-user-init.

Every case has a home of its own in a temporary folder and a complete
environment that names it; the real home, settings and keyring are never used."""
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
LINE = "/usr/share/fabric/bash/bashrc  # Fabric OS"
KEYS = ("interface.icon-theme", "sound.event-sounds", "sound.input-feedback-sounds", "wm.preferences.audible-bell")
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


class Welcome(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="fabric-welcome-")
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
        for key, value in zip(KEYS, ("'Adwaita'", "true", "true", "true")):
            (self.settings/f"org.gnome.desktop.{key}").write_text(value + "\n")
        self.before = self.look()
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

    def welcome(self, *args):
        p = self.run_(REPO/"bin/fabric-welcome", *args)
        return p.returncode == 0

    def init(self, *args):
        p = self.run_(REPO/"bin/fabric-user-init", *args)
        self.assertEqual(p.returncode, 0, p.stderr)

    def done(self):
        return (self.state/"user-init").read_text().split()

    def test_choosing_and_applying(self):
        (self.state/"user-init").write_text("choices-open\n")
        for name in ("terminal", "look", "keyring"):
            self.assertTrue(self.welcome("picked", name), name)
            self.assertFalse(self.welcome("is", name), name)
        self.assertTrue(self.welcome("pick", "look"))
        self.assertFalse(self.welcome("picked", "look"))
        self.welcome("pick", "look")
        self.assertTrue(self.welcome("picked", "look"))
        self.welcome("pick", "terminal")
        self.assertEqual(self.look(), self.before, "a tick alone changes nothing")
        self.assertTrue(self.welcome("apply"))
        self.assertFalse((self.home/".bashrc").exists())
        self.assertIn("Yaru-prussiangreen", self.look()[0])
        self.assertEqual(self.look()[1:], ["false\n"] * 3)
        self.assertEqual(self.keyrings.stat().st_mode & 0o777, 0o700)
        self.assertEqual((self.keyrings/"Default_keyring.keyring").stat().st_mode & 0o777, 0o600)
        self.assertNotIn("choices-open", self.done())
        self.assertFalse((self.state/"welcome").exists())

    def test_the_look_goes_back(self):
        self.assertTrue(self.welcome("set", "look", "on") and self.welcome("is", "look"))
        self.assertTrue(self.welcome("set", "look"))
        self.assertEqual(self.look(), self.before)
        self.assertFalse(self.welcome("is", "look"))

    def test_the_terminal(self):
        rc = self.home/".bashrc"
        self.assertTrue(self.welcome("set", "terminal", "on") and self.welcome("set", "terminal", "on"))
        self.assertEqual(rc.read_text().count(LINE), 1)
        self.assertIn("# skel", rc.read_text())
        rc.write_text(rc.read_text() + "alias mine=true\n")
        self.assertTrue(self.welcome("set", "terminal"))
        self.assertNotIn(LINE, rc.read_text())
        self.assertIn("alias mine", rc.read_text())

    def test_a_keyring_stays(self):
        self.assertTrue(self.welcome("set", "keyring"))
        self.assertFalse(self.welcome("can", "keyring"))
        self.assertFalse(self.welcome("set", "keyring", "off"))
        self.assertTrue((self.keyrings/"default").exists())

    def test_without_an_encrypted_disk(self):
        self.disk("part")
        self.assertFalse(self.welcome("picked", "keyring"))
        self.assertTrue(self.welcome("apply"))
        self.assertFalse(self.keyrings.exists())
        self.assertTrue(self.welcome("is", "terminal"))
        self.assertTrue(self.welcome("set", "keyring") and self.welcome("is", "keyring"))

    def test_what_belongs_to_somebody_is_left_alone(self):
        self.keyrings.mkdir(parents=True)
        (self.keyrings/"default").write_text("mine\n")
        (self.home/"dots").write_text("# dots\n")
        (self.home/".bashrc").symlink_to(self.home/"dots")
        self.assertTrue(self.welcome("apply"))
        self.assertEqual((self.keyrings/"default").read_text(), "mine\n")
        self.assertEqual((self.home/"dots").read_text(), "# dots\n")
        self.assertTrue((self.home/".bashrc").is_symlink())

    def test_a_failure_is_told_and_asked_again(self):
        (self.state/"user-init").write_text("choices-open\n")
        (self.t/"broken").touch()
        self.assertFalse(self.welcome("apply"))
        self.assertIn("notify-send", (self.t/"log").read_text())
        self.assertIn("choices-open", self.done())

    def test_bad_names(self):
        for args in (("set", "nothing", "on"), ("is", "x"), ("set", "look", "maybe"), ("nonsense",)):
            self.assertFalse(self.welcome(*args), args)

    def test_a_new_user_is_asked_until_the_answer(self):
        for n in (1, 2):
            self.init("--login")
            self.assertEqual(self.done().count("choices-open"), 1)
            self.assertEqual((self.t/"log").read_text().count("setsid -f fabric-welcome --login"), n)
            if n == 1:   # each run rebuilds the boot image in the background
                self.assertEqual((self.t/"log").read_text().count("fabric-theme apply"), 1)
        self.assertEqual(self.look(), self.before)
        self.assertFalse((self.home/".bashrc").exists() or self.keyrings.exists())

    def test_a_user_from_before_is_not_asked(self):
        (self.state/"user-init").write_text("desktop-settings\n")
        self.init("--login")
        self.assertNotIn("choices-open", self.done())
        self.assertNotIn("setsid", (self.t/"log").read_text())
        self.assertTrue(self.welcome("is", "look"))
        self.assertEqual(self.look(), self.before)
        self.assertFalse((self.home/".bashrc").exists() or self.keyrings.exists())


if __name__ == "__main__":
    unittest.main()
