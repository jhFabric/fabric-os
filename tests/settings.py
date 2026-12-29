#!/usr/bin/python3
"""fabric-default, fabric-network and fabric-region on stand-ins: which system
service is asked for what. Nothing here changes a real setting."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest

REPO = Path(__file__).resolve().parents[1]
LOG = 'printf "%s|" "${0##*/}" "$@" >>"$T/log"; echo >>"$T/log"\n'
STUBS = {
    "busctl": '[[ " $* " == *" get-property "* ]] && { cat "$T/dns"; exit; }\n' + LOG,
    "hostnamectl": '[[ $# == 1 ]] && { echo oldname; exit; }\n' + LOG,
    "timedatectl": 'case $1 in list-timezones) printf "%s\\n" Europe/Berlin America/New_York Asia/Tokyo; exit;; show) echo UTC; exit;; esac\n' + LOG,
    "localectl": LOG, "notify-send": "exit 0",
    "sudo": LOG + '[[ $1 != */fabric-host-files ]] || rm "$FABRIC_DNS_FILE"',
    "fzf": 'cat >"$T/offered"; grep "^Zeta" "$T/offered"',
    "xdg-mime": 'f="$T/mime/${3//\\//_}"; [[ $1 == query ]] && { cat "$f" 2>/dev/null; exit; }; echo "$2" >"$T/mime/${3//\\//_}"',
}


class Settings(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="fabric-settings-")
        self.addCleanup(tmp.cleanup)
        self.t = t = Path(tmp.name)
        self.apps = t/"home/.local/share/applications"
        for d in (t/"bin", t/"mime", self.apps):
            d.mkdir(parents=True)
        for name, body in STUBS.items():
            (t/"bin"/name).write_text("#!/bin/bash\n" + body + "\n")
            (t/"bin"/name).chmod(0o755)
        (t/"log").touch()
        self.dns([])
        (t/"locales").write_text("de_AT.UTF-8 UTF-8\nde_DE.UTF-8 UTF-8\n")
        subprocess.run(["make", "-s", "plugin-index", f"OUT={t/'index.json'}"], cwd=REPO, check=True)
        self.env = dict(T=str(t), HOME=str(t/"home"), LC_ALL="C.UTF-8", FABRIC_SH=str(REPO/"share/sh"),
                        FABRIC_LOCALES=str(t/"locales"), FABRIC_PLUGIN_INDEX=str(t/"index.json"),
                        FABRIC_DNS_FILE=str(t/"old-dns.conf"), PATH=f"{t/'bin'}:{REPO/'bin'}:/usr/bin")

    def dns(self, servers):
        data = {"domains": {"type": "a{sv}", "data": {"*": {"type": "a{sv}", "data": {
            "servers": {"type": "as", "data": servers}}}}}} if servers else {}
        (self.t/"dns").write_text(json.dumps({"type": "a{sv}", "data": data}))

    def call(self, *args, ok=True):
        p = subprocess.run([REPO/"bin"/args[0], *args[1:]], env=self.env, text=True, capture_output=True, timeout=30)
        self.assertEqual(p.returncode == 0, ok, p.stdout + p.stderr)
        return p.stdout.strip()

    def log(self):
        return (self.t/"log").read_text().splitlines()

    def test_dns_is_networkmanagers_own_setting(self):
        self.assertEqual(self.call("fabric-network", "dns"), "DHCP")
        self.call("fabric-network", "dns", "is-dhcp")
        self.call("fabric-network", "dns", "custom", "1.1.1.1, 2620:fe::fe")
        self.assertIn('GlobalDnsConfiguration|a{sv}|1|domains|a{sv}|1|*|a{sv}|1|servers|as|2|1.1.1.1|2620:fe::fe|', self.log()[0])
        self.assertFalse([line for line in self.log() if line.startswith("sudo")])
        self.dns(["1.1.1.1", "9.9.9.9"])
        self.assertEqual(self.call("fabric-network", "dns"), "Custom: 1.1.1.1 9.9.9.9")
        self.call("fabric-network", "dns", "is-custom")
        self.call("fabric-network", "dns", "dhcp")
        self.assertTrue(self.log()[-1].endswith("GlobalDnsConfiguration|a{sv}|0|"), self.log()[-1])

    def test_dns_from_before(self):
        old = self.t/"old-dns.conf"
        old.write_text("[global-dns-domain-*]\nservers=8.8.8.8,8.8.4.4\n")
        self.assertEqual(self.call("fabric-network", "dns"), "Custom: 8.8.8.8 8.8.4.4")
        self.call("fabric-network", "dns", "dhcp")
        self.assertFalse(old.exists())
        self.assertEqual([line.split("|")[0] for line in self.log()], ["sudo", "sudo", "busctl"])

    def test_bad_servers_change_nothing(self):
        for bad in ("", "one.one", "1.1.1.1 $(id)"):
            self.call("fabric-network", "dns", "custom", bad, ok=False)
        self.assertEqual(self.log(), [])

    def test_host_name(self):
        self.call("fabric-network", "hostname", "set", "new-name")
        self.call("fabric-network", "hostname", "set", "oldname")
        self.call("fabric-network", "hostname", "set", "Bad_Name", ok=False)
        self.assertEqual(self.log(), ["hostnamectl|hostname|new-name|"])

    def test_region(self):
        self.call("fabric-region", "timezone", "set", "new york")
        self.call("fabric-region", "formats", "set", "de_DE")
        zone, formats = self.log()
        self.assertEqual(zone, "timedatectl|set-timezone|America/New_York|")
        self.assertTrue(formats.startswith("localectl|set-locale|"))
        self.assertIn("LC_TIME=de_DE.UTF-8|", formats)

    def test_default_apps(self):
        for name, mime in (("Zeta", "image/png"), ("Alpha", "text/plain")):
            (self.apps/f"{name}.desktop").write_text(f"[Desktop Entry]\nName={name}\nExec=x\nMimeType={mime};\n")
        self.call("fabric-default", "pick", "image/png")
        # The apps of this machine are listed, too.
        rows = (self.t/"offered").read_text().splitlines()
        self.assertLess(rows.index("Zeta.desktop\tZeta\topens it"), rows.index("Alpha.desktop\tAlpha\t"))
        self.assertIn(".png\tZeta\timage/png", self.call("fabric-default", "types"))
        self.call("fabric-default", "open", "image/png", "Alpha.desktop")
        self.assertIn(".png\tAlpha\timage/png", self.call("fabric-default", "types"))
        self.call("fabric-default", "open", "image/png", "nonsense", ok=False)
        self.call("fabric-default", "nonsense", ok=False)

    def test_accounts_and_services_come_from_the_plugins(self):
        self.env.update(FABRIC_PLUGIN_SYSTEM=str(REPO/"plugins"))
        ids = [row.split("\t")[2] for row in self.call("fabric-account", "list", "ai").splitlines()]
        self.assertEqual(ids, ["claude", "codex", "gemini", "mistral"])
        self.assertIn("\tnextcloud", self.call("fabric-account", "list", "files"))
        conf = self.t/"home/.config/fabric"
        conf.mkdir(parents=True)
        (conf/"plugins.json").write_text('{"disabled": ["agents"]}')
        self.assertEqual(self.call("fabric-account", "list", "ai"), "")
        for name in ("tidal-hifi", "spotify-launcher"):
            (self.t/"bin"/name).write_text("#!/bin/sh\n")
            (self.t/"bin"/name).chmod(0o755)
        choices = self.call("../plugins/streaming/bin/fabric-streaming", "choices").splitlines()
        self.assertEqual(choices, ["TIDAL\tapp · current\ttidal", "Spotify\tapp\tspotify"])
        self.call("../plugins/streaming/bin/fabric-streaming", "name", "nonsense", ok=False)

    def test_the_doctor_looks_at_plugins_and_profile(self):
        self.env.update(FABRIC_PLUGIN_SYSTEM=str(REPO/"plugins"), USER="me")
        # The doctor finds the user's home through getent, as under sudo.
        for name, body in {"getent": 'echo "me:x:1000:1000::$HOME:/bin/bash"', "journalctl": "exit 1",
                           "systemctl": '[[ " $* " == *" is-active "*"old.service"* ]]'}.items():
            (self.t/"bin"/name).write_text("#!/bin/bash\n" + body + "\n")
            (self.t/"bin"/name).chmod(0o755)
        own, conf, profile = self.t/"home/.local/share/fabric/plugins", self.t/"home/.config/fabric", self.t/"profile"
        for name, more in {"lonely": {"requires": ["nowhere"]}, "old": {"units": ["old.service"]}, "typo": {"comands": []}}.items():
            (own/name).mkdir(parents=True)
            (own/name/"plugin.json").write_text(json.dumps({"id": name, "name": name, "version": "1.0.0", "api": 1, **more}))
        conf.mkdir(parents=True)
        profile.mkdir()
        (conf/"plugins.json").write_text('{"disabled": ["old"]}')
        (profile/"link.sh").write_text('#!/bin/sh\necho "  ok        ~/a"\necho "  link      ~/b"\n')
        (profile/"link.sh").chmod(0o755)
        (conf/"themes").symlink_to(profile/"home/themes")
        out = self.call("fabric-doctor", ok=False)
        for text in ("lonely: needs nowhere, which is off or not installed", "old is off, but old.service runs",
                     "typo: unknown key 'comands'", "not linked yet", "link      ~/b"):
            self.assertIn(text, out)
        self.assertNotIn("~/a", out)


if __name__ == "__main__":
    unittest.main()
