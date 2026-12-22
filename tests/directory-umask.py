#!/usr/bin/python3
"""Exercise directory creation with restrictive umasks and no real privileges."""
from contextlib import contextmanager, redirect_stderr
import io
import os
from pathlib import Path
import runpy
import stat
import tempfile
import unittest
from unittest import mock

REPO = Path(__file__).resolve().parent.parent
HOST_FILES = runpy.run_path(str(REPO/"libexec/fabric-host-files"))
UPDATE = HOST_FILES["update"]
DELIVERY_MAIN = runpy.run_path(str(REPO/"libexec/fabric-delivery"))["main"]


def mode(path):
    return stat.S_IMODE(path.stat().st_mode)


def current_umask():
    value = os.umask(0)
    os.umask(value)
    return value


@contextmanager
def call_umask(value):
    previous = os.umask(value)
    try:
        yield
    finally:
        os.umask(previous)


class DirectoryUmaskTests(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix="fabric-umask-")
        self.root = Path(self.temporary.name)

    def tearDown(self):
        self.temporary.cleanup()

    def host_update(self, target, data, mask, euid):
        with call_umask(mask), mock.patch("os.geteuid", return_value=euid), \
                redirect_stderr(io.StringIO()):
            UPDATE(target, data)
            self.assertEqual(current_umask(), mask, "caller umask was not restored")

    def delivery_init(self, base, mask):
        index = self.root/"delivery-index.json"
        if not index.exists():
            index.write_text('{"fixture":{"tier":"core","fromCore":false,'
                             '"installOnUpdate":true,"renamedFrom":[]}}')
            index.chmod(0o644)
        # The same OWNER seam as tests/plugin-adopt.sh simulates the administrator
        # without sudo. Action init never calls the pacman double or a real pacman.
        DELIVERY_MAIN.__globals__.update(
            OWNER=os.geteuid(), BASE=base, STATE=base/"plugin-delivery.json",
            INDEX=index, PACMAN=str(self.root/"unused-pacman"))
        with call_umask(mask), redirect_stderr(io.StringIO()):
            DELIVERY_MAIN("init")
            self.assertEqual(current_umask(), mask, "caller umask was not restored")

    def test_delivery_root_directories_ignore_umask(self):
        for mask in (0o022, 0o077):
            with self.subTest(mask=oct(mask)):
                base = self.root/f"delivery-{mask:o}"
                self.delivery_init(base, mask)
                self.assertEqual(mode(base), 0o755)
                self.assertEqual(mode(base/"plugin-delivery.json"), 0o644)

    def test_delivery_preserves_existing_directory_mode(self):
        base = self.root/"delivery-existing"
        base.mkdir()
        base.chmod(0o700)
        self.delivery_init(base, 0o077)
        self.assertEqual(mode(base), 0o700)

    def test_host_files_root_directories_ignore_umask(self):
        for mask in (0o022, 0o077):
            with self.subTest(mask=oct(mask)):
                base = self.root/f"root-{mask:o}"
                target = base/"one"/"two"/"resolved.conf"
                self.host_update(target, b"fixture\n", mask, 0)
                for directory in (target.parent, target.parent.parent,
                                  target.parent.parent.parent):
                    self.assertEqual(mode(directory), 0o755)
                self.assertEqual(mode(target), 0o644)

    def test_host_files_user_directories_keep_user_umask(self):
        for mask, expected in ((0o022, 0o755), (0o077, 0o700)):
            with self.subTest(mask=oct(mask)):
                base = self.root/f"user-{mask:o}"
                target = base/"one"/"two"/"settings.conf"
                self.host_update(target, b"fixture\n", mask, 1000)
                for directory in (target.parent, target.parent.parent,
                                  target.parent.parent.parent):
                    self.assertEqual(mode(directory), expected)

    def test_existing_directory_backup_mode_and_owner_are_preserved(self):
        directory = self.root/"existing"
        directory.mkdir()
        directory.chmod(0o700)
        target = directory/"pacman.conf"
        target.write_bytes(b"original\n")
        target.chmod(0o640)
        before = target.stat()
        self.host_update(target, b"changed\n", 0o077, 0)
        backup = Path(f"{target}.pre-fabric")
        self.assertEqual(backup.read_bytes(), b"original\n")
        self.assertEqual(mode(directory), 0o700)
        for path in (target, backup):
            info = path.stat()
            self.assertEqual(mode(path), 0o640)
            self.assertEqual((info.st_uid, info.st_gid), (before.st_uid, before.st_gid))

    def test_fido2_stays_private_and_root_parent_is_public(self):
        target = self.root/"fido-root"/"fido2"/"fido2"
        self.host_update(target, b"fixture:example\n", 0o077, 0)
        self.assertEqual(mode(target.parent), 0o755)
        self.assertEqual(mode(target), 0o600)

    def test_temporary_directories_stay_private(self):
        target = self.root/"temporary"/"pacman.conf"
        target.parent.mkdir()
        target.write_bytes(b"original\n")
        real_temporary_directory = tempfile.TemporaryDirectory
        observed = []

        class RecordingTemporaryDirectory:
            def __init__(self, *args, **kwargs):
                self.context = real_temporary_directory(*args, **kwargs)

            def __enter__(self):
                name = self.context.__enter__()
                observed.append(mode(Path(name)))
                return name

            def __exit__(self, *args):
                return self.context.__exit__(*args)

        with mock.patch.object(HOST_FILES["tempfile"], "TemporaryDirectory",
                               RecordingTemporaryDirectory):
            self.host_update(target, b"changed\n", 0o077, 0)
        self.assertGreaterEqual(len(observed), 2)  # Staging and original backup.
        self.assertTrue(all(value == 0o700 for value in observed), observed)

    def test_fabric_setup_sets_umask_only_after_root_check(self):
        lines = (REPO/"bin/fabric-setup").read_text().splitlines()
        root_check = next(i for i, line in enumerate(lines) if "(( EUID == 0 ))" in line)
        self.assertEqual(lines[root_check + 1].strip(), "umask 022")


if __name__ == "__main__":
    unittest.main(verbosity=2)
