"""VM transport regressions. No libvirt daemon or real GPU needed."""
import sys
import unittest
from pathlib import Path
from xml.etree import ElementTree as ET

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "plugins/vm"))
from graphics import create_args, transport, upgrade

OLD = """<domain><devices>
<disk type="file"><source file="/images/a&amp;b"/></disk>
<graphics type="spice"><listen type="none"/><gl enable="yes" rendernode="/old"/></graphics>
<video><model type="virtio"><acceleration accel3d="yes"/></model></video>
</devices></domain>"""


class Graphics(unittest.TestCase):
    def test_create(self):
        amd = ("/amd", "amdgpu")
        nv = ("/nv", "nvidia")
        for devices in ([nv, amd], [amd, nv]):
            self.assertEqual(create_args(*transport(devices)), [
                "--video", "virtio,accel3d=yes", "--graphics", "spice,listen=none",
                "--graphics", "egl-headless,gl.rendernode=/amd"])
        self.assertIn("gl.enable=yes", create_args(*transport([amd]))[-1])
        self.assertEqual(create_args(*transport([])), ["--graphics", "spice"])

    def test_cold_upgrade(self):
        result = upgrade(OLD, "/amd", True)
        root = ET.fromstring(result)
        self.assertIsNone(root.find(".//graphics[@type='spice']/gl"))
        self.assertEqual(root.find(".//graphics[@type='egl-headless']/gl").get("rendernode"), "/amd")
        self.assertEqual(root.find(".//acceleration").get("accel3d"), "yes")
        self.assertEqual(root.find(".//disk/source").get("file"), "/images/a&b")
        self.assertIsNone(upgrade(result, "/amd", True))

    def test_preserve_other_guests(self):
        self.assertIsNone(upgrade(OLD, "/amd", False))
        self.assertIsNone(upgrade(OLD, None, False))
        for xml in (OLD.replace('accel3d="yes"', 'accel3d="no"'),
                    OLD.replace('type="none"', 'type="address"'),
                    OLD.replace('<devices>', '<metadata><o:os xmlns:o="urn:os" id="win11"/></metadata><devices>')):
            self.assertIsNone(upgrade(xml, "/amd", True))

    def test_legacy_qxl(self):
        xml = OLD.replace('type="virtio"', 'type="qxl" vram="65536"')
        for separate in (False, True):
            root = ET.fromstring(upgrade(xml, "/amd", separate))
            self.assertEqual(root.find(".//model").attrib, {"type": "virtio"})
            self.assertEqual(len(root.findall(".//graphics")), 1 + separate)


if __name__ == "__main__":
    unittest.main()
