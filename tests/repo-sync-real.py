#!/usr/bin/python3
"""Real-pacman proof of the [fabric] database sync, under fakeroot.

Runs the real libexec/fabric-repo-sync with the real pacman against a local
file:// repository, with every path (dbpath, cachedir, gpgdir, logfile)
pointing into a temporary directory. No system database, keyring or log is
touched; fakeroot only fakes getuid() so pacman accepts the unprivileged
run. The repository is signed with a throwaway key, so Required
DatabaseRequired is verified for real, and an empty keyring proves the
signature failure path.
"""
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile

REPO = Path(__file__).resolve().parent.parent
HELPER = REPO/"libexec/fabric-repo-sync"
CORE_SENTINEL = b"CORE DB SENTINEL\n"
EXTRA_SENTINEL = b"EXTRA DB SENTINEL\n"


def run(command, *, env=None, **kwargs):
    return subprocess.run(command, env=env, text=True, capture_output=True,
                          timeout=120, **kwargs)


def isolated(*args):
    return ["/usr/bin/env", "-i", "PATH=/usr/bin:/bin", *args]


def main():
    for tool in ("fakeroot", "pacman", "repo-add", "gpg"):
        if not shutil.which(tool):
            sys.exit(f"{tool} missing: sudo pacman -S fakeroot pacman gnupg (base-devel)")
    if not HELPER.exists():
        sys.exit(f"{HELPER} missing")

    with tempfile.TemporaryDirectory(prefix="fabric-repo-sync-real-") as temporary:
        root = Path(temporary)
        home = root/"home"
        home.mkdir()
        gpg = root/"gpg"
        gpg.mkdir(mode=0o700)
        gpg_empty = root/"gpg-empty"
        gpg_empty.mkdir(mode=0o700)
        repo = root/"repo"
        repo.mkdir()

        # A minimal package and a local file:// repository, signed with a
        # throwaway key whose home doubles as the pacman GPGDir (its own key
        # is ultimately trusted there, like fabric-setup's locally signed
        # repository key is on a real system).
        pkg = root/"pkg"
        pkg.mkdir()
        (pkg/".PKGINFO").write_text(
            "pkgname = fabric-repo-test\npkgver = 1.0-1\n"
            "pkgdesc = repo sync proof\narch = any\nbuilddate = 1760000000\n"
            "packager = Test <test@localhost>\nsize = 100\n")
        package = repo/"fabric-repo-test-1.0-1-any.pkg.tar.gz"
        subprocess.run(["tar", "-czf", str(package), ".PKGINFO"],
                       cwd=pkg, check=True, capture_output=True)
        gpg_env = {"PATH": "/usr/bin:/bin", "HOME": str(home), "GNUPGHOME": str(gpg)}
        result = run(isolated(f"HOME={home}", f"GNUPGHOME={gpg}", "gpg", "--batch",
                              "--pinentry-mode", "loopback", "--passphrase", "",
                              "--quick-gen-key", "Fabric Repo Test <test@localhost>",
                              "rsa2048", "sign", "never"), env={})
        assert result.returncode == 0, result.stderr
        result = run(isolated(f"GNUPGHOME={gpg}", "gpg", "--batch", "--with-colons", "-K"),
                     env={})
        fingerprint = next(line.split(":")[9] for line in result.stdout.splitlines()
                           if line.startswith("fpr:"))
        result = run(isolated(f"HOME={home}", f"GNUPGHOME={gpg}", "repo-add", "--sign",
                              "--key", fingerprint, str(repo/"fabric.db.tar.gz"),
                              str(package)), env={})
        assert result.returncode == 0, result.stderr
        assert (repo/"fabric.db.tar.gz.sig").exists(), "repository was not signed"

        def conf(dbpath, gpgdir, section, logfile):
            path = root/f"conf-{dbpath.name}.conf"
            path.write_text(
                "[options]\n"
                "Architecture = auto\n"
                f"DBPath = {dbpath}\n"
                f"GPGDir = {gpgdir}\n"
                f"LogFile = {logfile}\n"
                "\n[core]\nSigLevel = Required DatabaseOptional\n"
                "Server = file:///nonexistent/core\n"
                "\n[extra]\nSigLevel = Required DatabaseOptional\n"
                "Server = file:///nonexistent/extra\n"
                f"\n{section}\n")
            return path

        def dbpath(name):
            path = root/name
            (path/"sync").mkdir(parents=True)
            (path/"sync/core.db").write_bytes(CORE_SENTINEL)
            (path/"sync/extra.db").write_bytes(EXTRA_SENTINEL)
            return path

        def sync_listing(path):
            return sorted(p.name for p in (path/"sync").iterdir())

        def sync(db, gpgdir, section, logfile=None):
            logfile = logfile or root/f"{db.name}.log"
            result = run(isolated(f"HOME={home}", "fakeroot", "/bin/bash",
                                  str(HELPER), str(conf(db, gpgdir, section, logfile))),
                         env={})
            return result, logfile

        def assert_sentinels(db, out):
            assert (db/"sync/core.db").read_bytes() == CORE_SENTINEL, out
            assert (db/"sync/extra.db").read_bytes() == EXTRA_SENTINEL, out

        signed = (f"[fabric]\nSigLevel = Required DatabaseRequired\n"
                  f"Server = file://{repo}")

        # 1. Signed repository, key present: the database is fetched and
        #    verifies; core and extra are never touched (their servers do not
        #    exist, so including them would fail the run).
        db = dbpath("db-ok")
        result, logfile = sync(db, gpg, signed)
        out = result.stdout + result.stderr
        assert result.returncode == 0, out
        assert "database synced" in out, out
        assert sync_listing(db) == ["core.db", "extra.db", "fabric.db", "fabric.db.sig"], sync_listing(db)
        assert_sentinels(db, out)
        assert (db/"sync/fabric.db").stat().st_size > 0
        assert logfile.exists(), "pacman did not write the configured logfile"
        # The installed database is readable by pacman itself (against a
        # clean copy, without the sentinel files, which are no real archives).
        readable = root/"db-readable"
        (readable/"sync").mkdir(parents=True)
        shutil.copy(db/"sync/fabric.db", readable/"sync/fabric.db")
        shutil.copy(db/"sync/fabric.db.sig", readable/"sync/fabric.db.sig")
        result = run(isolated(f"HOME={home}", "fakeroot", "pacman", "-Ss",
                              "fabric-repo-test", "--config", str(conf(db, gpg, signed, root/'x.log')),
                              "--dbpath", str(readable)), env={})
        assert result.returncode == 0, result.stderr
        assert "fabric/fabric-repo-test 1.0-1" in result.stdout, result.stdout
        print("ok - real pacman: signed [fabric] database syncs and verifies; core and extra untouched")

        # 2. Signature failure: an empty keyring must fail, name problem and
        #    remedy, and leave no database behind (pacman keeps failed
        #    downloads in its dbpath; the helper's temporary one absorbs them).
        db = dbpath("db-badsig")
        result, _ = sync(db, gpg_empty, signed)
        out = result.stdout + result.stderr
        assert result.returncode == 1, out
        assert "signature verification failed" in out, out
        assert "Remedy:" in out and "sudo fabric-setup" in out, out
        assert sync_listing(db) == ["core.db", "extra.db"], sync_listing(db)
        assert_sentinels(db, out)
        print("ok - real pacman: signature failure leaves no database and names problem and remedy")

        # 3. Network failure: a nonexistent server.
        db = dbpath("db-nonet")
        result, _ = sync(db, gpg, f"[fabric]\nSigLevel = Required DatabaseRequired\n"
                                  f"Server = file://{root/'nonexistent'}")
        out = result.stdout + result.stderr
        assert result.returncode == 1, out
        assert "download failed (network or server unreachable)" in out, out
        assert sync_listing(db) == ["core.db", "extra.db"], sync_listing(db)
        assert_sentinels(db, out)
        print("ok - real pacman: network failure leaves no database and names problem and remedy")

        # 4. Present database: nothing happens, the file is not re-fetched.
        db = dbpath("db-present")
        (db/"sync/fabric.db").write_bytes(b"PREEXISTING\n")
        result, _ = sync(db, gpg, signed)
        out = result.stdout + result.stderr
        assert result.returncode == 0, out
        assert "nothing to do" in out, out
        assert (db/"sync/fabric.db").read_bytes() == b"PREEXISTING\n"
        assert sync_listing(db) == ["core.db", "extra.db", "fabric.db"]
        print("ok - real pacman: present database is left alone")

        # 5. User-adjusted section: SigLevel = Never against an empty keyring
        #    must succeed, because the user's SigLevel applies unchanged.
        db = dbpath("db-custom")
        result, _ = sync(db, gpg_empty, f"[fabric]\nSigLevel = Never\nServer = file://{repo}")
        out = result.stdout + result.stderr
        assert result.returncode == 0, out
        assert (db/"sync/fabric.db").stat().st_size > 0
        assert_sentinels(db, out)
        print("ok - real pacman: a user-adjusted SigLevel applies unchanged")

    print("repo-sync real pacman: ok")


if __name__ == "__main__":
    main()
