"""Test the core palette with no session, personal checkout or installed apps."""
import json
import os
from pathlib import Path
import plistlib
import runpy
import subprocess
import tempfile
import unittest
from unittest.mock import patch


class Theme(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        home = Path(tmp.name)
        self.config = home / "config"
        self.state = home / "state/fabric/theme"
        self.cache = home / "cache/bat/themes.bin"
        env = dict(HOME=str(home), XDG_CONFIG_HOME=str(self.config),
                   XDG_STATE_HOME=str(home / "state"), XDG_CACHE_HOME=str(home / "cache"))
        with patch.dict(os.environ, env):
            self.theme = runpy.run_path("bin/fabric-theme")
        self.theme["SHIPPED"][:] = [Path("share/themes")]
        self.build = self.enterContext(patch("subprocess.run", side_effect=self.build_cache))

    def build_cache(self, args, **kwargs):
        self.assertEqual(args, ["bat", "cache", "--build"])
        self.cache.parent.mkdir(parents=True, exist_ok=True)
        self.cache.touch()

    def render(self, slug="plateau", mode="dark"):
        s = self.theme["scheme"](slug, mode)
        for app in ("fastfetch", "fzf", "eza", "bat"):
            self.theme["t_" + app](s, mode)
        return s

    def test_round_trip(self):
        for slug, mode in (("plateau", "dark"), ("plateau", "light"),
                           ("catppuccin", "dark"), ("plateau", "dark")):
            s = self.render(slug, mode)
            data = json.loads((self.config / "fastfetch/config.jsonc").read_text())
            self.assertEqual(data["display"]["color"]["output"], "#" + s["base06"])
            self.assertIn("bg:#" + s["base00"], (self.state / "fzf").read_text())
            self.assertIn("#" + s["base0C"], (self.config / "eza/theme.yml").read_text())
            bat = plistlib.loads((self.config / "bat/themes/Fabric.tmTheme").read_bytes())
            self.assertEqual(bat["settings"][0]["settings"]["background"], "#" + s["base00"])
        self.render()
        self.assertEqual(self.build.call_count, 4)
        self.cache.unlink()
        self.render()
        self.assertEqual(self.build.call_count, 5)

    def test_personal_files(self):
        config = self.config / "fastfetch/config.jsonc"
        config.parent.mkdir(parents=True)
        config.write_text("// my layout")
        bat = self.config / "bat/config"
        bat.parent.mkdir()
        bat.symlink_to("my-config")
        self.render()
        eza = self.config / "eza/theme.yml"
        eza.write_text("custom")
        self.render("nord")
        self.assertEqual(config.read_text(), "// my layout")
        self.assertTrue(bat.is_symlink())
        self.assertEqual(eza.read_text(), "custom")

    def test_retry_failed_cache(self):
        self.build.side_effect = subprocess.CalledProcessError(1, "bat")
        with self.assertRaises(subprocess.CalledProcessError):
            self.render()
        self.assertFalse((self.config / "bat/config").exists())
        self.build.side_effect = self.build_cache
        self.render()
        self.assertIn("--theme=Fabric", (self.config / "bat/config").read_text())


if __name__ == "__main__":
    unittest.main()
