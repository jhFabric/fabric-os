#!/usr/bin/env python3
"""The documentation: generated pages, links between pages, the file list."""
import re
import subprocess
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parents[1]


class Docs(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = tempfile.TemporaryDirectory()
        cls.generated = Path(cls.tmp.name)
        subprocess.run([REPO / "docs/gen-reference.py", REPO, cls.generated], check=True)

    @classmethod
    def tearDownClass(cls):
        cls.tmp.cleanup()

    def test_generated_pages(self):
        commands = (self.generated / "commands.md").read_text()
        for f in [*(REPO / "bin").glob("fabric-*"), *(REPO / "plugins").glob("*/bin/fabric-*")]:
            self.assertIn(f"\n## {f.name}\n", commands)
        # Built into a package: no path of the checkout.
        self.assertNotIn(str(REPO), commands)
        ipc = (self.generated / "ipc.md").read_text()
        count = sum(len(re.findall(r"^ *IpcHandler \{", f.read_text(), re.M))
                    for d in ("shell", "plugins") for f in (REPO / d).rglob("*.qml"))
        self.assertEqual(len(re.findall(r"^## ", ipc, re.M)), count)

    def test_links(self):
        def anchors(text):
            return {re.sub(r"[^\w\- ]", "", h.lower()).strip().replace(" ", "-") for h in re.findall(r"^#+ (.+)$", text, re.M)}
        pages = [REPO / "README.md", *(REPO / "docs").glob("*.md"), *(REPO / "docs/internals").glob("*.md")]
        for page in pages:
            for link in re.findall(r"\]\(([^)\s]+)\)", page.read_text()):
                if "://" in link:
                    continue
                name, _, anchor = link.partition("#")
                target = (page.parent / name) if name else page
                if not target.exists():
                    target = self.generated / Path(name).name
                self.assertTrue(target.exists(), f"{page.name}: {link}")
                if anchor:
                    self.assertIn(anchor, anchors(target.read_text()), f"{page.name}: {link}")

    def test_settings_files_are_listed(self):
        page = (REPO / "docs/files.md").read_text()
        code = "".join(f.read_text(errors="ignore") for d in ("bin", "libexec", "share/hypr", "share/python")
                       for f in (REPO / d).rglob("*") if f.is_file() and "__pycache__" not in f.parts)
        for name in set(re.findall(r"\.config\}?/fabric/(?:hypr/)?([a-z-]+\.(?:json|lua|yaml|conf))", code)):
            self.assertIn(name, page)


if __name__ == "__main__":
    unittest.main()
