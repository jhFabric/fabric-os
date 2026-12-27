#!/usr/bin/env bash
# No sudo, system services, actual user files, or host boot entries.
set -euo pipefail
python3 - <<'PY'
from pathlib import Path
import io, tempfile, runpy, os, stat
import unittest.mock as mock

ops = runpy.run_path("libexec/fabric-host-files")
update, backup, pam, splash = (ops[n] for n in ("update", "backup", "pam", "splash"))
with tempfile.TemporaryDirectory() as root:
    d = Path(root)
    file = d/"pacman.conf"
    file.write_bytes(b"original")
    file.chmod(0o640)
    original = d/"pacman.conf.pre-fabric"
    update(file, b"Color")
    update(file, b"Color + repository")
    update(file, b"Color + repository")
    assert original.read_bytes() == b"original"
    assert [f.read_bytes() for f in d.glob("pacman.conf.pre-fabric.*")] == [b"Color"]
    assert stat.S_IMODE(file.stat().st_mode) == stat.S_IMODE(original.stat().st_mode) == 0o640
    assert file.stat().st_uid == original.stat().st_uid == os.getuid()
    assert file.stat().st_gid == original.stat().st_gid
    os.replace(original, file)
    assert file.read_bytes() == b"original"
    original.symlink_to(file)
    update(file, b"second")
    assert original.is_symlink() and file.read_bytes() == b"second"
    link = d/"resolv.conf"
    link.symlink_to("missing")
    backup(link)
    assert (d/"resolv.conf.pre-fabric").readlink() == Path("missing")
    try:
        update(link, b"bad")
    except ValueError:
        pass
    else:
        raise AssertionError("followed symlink")
    for failure in ("subprocess.run", "os.replace"):
        with mock.patch(failure, side_effect=OSError("interrupted")):
            try:
                update(file, b"not committed")
            except OSError:
                pass
            else:
                raise AssertionError(failure)
        assert file.read_bytes() == b"second"
    base = b"#auth sufficient pam_fprintd.so\nauth sufficient pam_fprintdXso\nauth include system-auth\n"
    sudo, polkit = d/"sudo", d/"polkit-1"
    for target in (sudo, polkit):
        target.write_bytes(base)
    pam("add", "pam_fprintd.so", d)
    pam("add", "pam_fprintd.so", d)
    for target in (sudo, polkit):
        assert target.read_bytes().count(b"\nauth      sufficient pam_fprintd.so\n") == 1
        assert target.with_suffix(".pre-fabric").read_bytes() == base
    pam("remove", "pam_fprintd.so", d)
    assert sudo.read_bytes() == polkit.read_bytes() == base
    polkit.write_bytes(b"auth sufficient pam_fprintd.so\n" + base)
    try:
        pam("add","pam_fprintd.so",d)
    except ValueError:
        pass
    else:
        raise AssertionError("unmanaged module")
    assert sudo.read_bytes() == base
    pamdir = d/"pam.d"
    pamdir.mkdir()
    for service in ("sudo", "polkit-1"):
        (pamdir/service).write_bytes(base)
    mapping = d/"fido2/fido2"
    with mock.patch.dict(os.environ, SUDO_USER="test"):
        for _ in range(2):
            with mock.patch("sys.stdin", buffer=io.BytesIO(b"test:example")):
                pam("add", "pam_u2f.so", pamdir)
        assert mapping.read_bytes() == b"test:example\n"
        assert stat.S_IMODE(mapping.stat().st_mode) == 0o600
        mapping.write_bytes(b"other:example\n")
        try:
            pam("remove", "pam_u2f.so", pamdir)
        except ValueError:
            pass
        else:
            raise AssertionError("foreign mappings")
        assert mapping.read_bytes() == b"other:example\n"
        mapping.write_bytes(b"test:example\n")
        pam("remove", "pam_u2f.so", pamdir)
        assert not mapping.exists() and mapping.with_suffix(".pre-fabric").is_file()
    options = "cryptdevice=UUID=aaa:root root=/dev/mapper/root"
    content = f"title   Fabric OS\nlinux   /vmlinuz-linux\noptions {options}\n".encode()
    own = d/"fabric.conf"
    foreign = d/"other.conf"
    own.write_bytes(content)
    foreign.write_bytes(content.replace(b"aaa", b"ccc"))
    archinstall = d/"2026-12-09_linux.conf"
    archinstall.write_bytes(content.replace(b"title   Fabric OS", b"title\tArch Linux (linux)"))
    snapshot = d/"snapshot.conf"
    snapshot.write_bytes(content.rstrip() + b" rootflags=subvol=@old\n")
    splash(d, options.replace("aaa","bbb"))
    assert own.read_bytes() == content
    splash(d, options)
    splash(d, options)
    assert own.read_bytes() == content.rstrip() + b" quiet splash\n"
    assert (d/"fabric.conf.pre-fabric").read_bytes() == content
    assert foreign.read_bytes() == content.replace(b"aaa", b"ccc")
    assert archinstall.read_bytes().endswith(options.encode() + b" quiet splash\n")
    assert snapshot.read_bytes().endswith(b"subvol=@old\n")
    assert not list(d.glob("fabric.conf.pre-fabric.*"))
print("backup, restore, PAM and boot entry isolation: ok")
PY
