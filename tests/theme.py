"""Test the core palette with no session, personal checkout or installed apps."""
import json
import os
from pathlib import Path
import plistlib
import re
import runpy
import shutil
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
        self.modules = ["title", "os", "kernel", "cpu", "memory", "colors"]
        self.defaults = self.enterContext(patch("subprocess.check_output",
            return_value=json.dumps({"modules": self.modules})))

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
            self.assertEqual(data["modules"], self.modules)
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

    def test_missing_modules_preserves_previous_config(self):
        self.render()
        path = self.config / "fastfetch/config.jsonc"
        previous = path.read_bytes()
        self.defaults.return_value = '{"modules": []}'
        with self.assertRaises(ValueError):
            self.render("nord")
        self.assertEqual(path.read_bytes(), previous)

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


class Roles(unittest.TestCase):
    def test_every_role_used_exists(self):
        # A role Theme.qml lacks is only "undefined" while the shell runs.
        known = set(re.findall(r"property \w+ (\w+)", Path("shell/Theme.qml").read_text())) | {"glyph", "slot"}
        for root in ("shell", "plugins"):
            for path in Path(root).rglob("*.qml"):
                code = re.sub(r"//.*", "", path.read_text())
                self.assertLessEqual(set(re.findall(r"\bTheme\.(\w+)", code)), known, path)


@unittest.skipUnless(shutil.which("fastfetch"), "fastfetch is not installed")
class Fastfetch(unittest.TestCase):
    def test_plain_invocation(self):
        with tempfile.TemporaryDirectory() as home:
            config = Path(home) / "config"
            with patch.dict(os.environ, HOME=home, XDG_CONFIG_HOME=str(config),
                            XDG_STATE_HOME=home + "/state", XDG_CACHE_HOME=home + "/cache"):
                theme = runpy.run_path("bin/fabric-theme")
                theme["t_fastfetch"](theme["scheme"]("plateau", "dark"), "dark")
                # Passing --structure here would hide a missing module list.
                output = subprocess.check_output(["fastfetch"], text=True, timeout=20)
                for key in ("OS", "Kernel", "CPU", "Memory"):
                    self.assertIn(key, output)


if __name__ == "__main__":
    unittest.main()
