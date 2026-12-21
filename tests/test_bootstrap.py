"""Runs bootstrap.sh's edits on the pinned termux-packages, then the edited
build-bootstraps.sh with stand-in packages: minutes of compiling replaced by seconds.

    python3 -m unittest discover -s tests

Needs git, dpkg-deb, zip and the network (it fetches the few files involved).
"""
import os
import pathlib
import re
import shutil
import subprocess
import tempfile
import unittest
import zipfile

REPO = pathlib.Path(__file__).resolve().parent.parent
REF = re.search(r"TERMUX_PACKAGES_REF: (\w+)", (REPO / ".github/workflows/termux-bootstrap.yml").read_text()).group(1)
PREFIX = "data/data/com.tenrex/files/usr"
SECOND_STAGE = "etc/termux/termux-bootstrap/second-stage/termux-bootstrap-second-stage.sh"


def run(*cmd, **kw):
    return subprocess.run([str(c) for c in cmd], check=True, text=True, stdout=subprocess.PIPE,
                          stderr=subprocess.STDOUT, **kw).stdout


class Bootstrap(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp = pathlib.Path(tempfile.mkdtemp(prefix="bootstrap-test-"))
        cls.addClassCleanup(shutil.rmtree, cls.tmp)
        cls.tree = cls.tmp / "termux-packages"
        cls.tree.mkdir()
        git = lambda *a: run("git", "-C", cls.tree, *a)
        git("init", "-q")
        git("remote", "add", "origin", "https://github.com/termux/termux-packages")
        git("sparse-checkout", "set", "--no-cone", "/repo.json", "/scripts/", "/packages/nano/", "/packages/termux-tools/")
        git("fetch", "-q", "--depth", "1", "--filter=blob:none", "origin", REF)
        git("checkout", "-q", "FETCH_HEAD")
        cls.patch()

    @classmethod
    def patch(cls):
        env = dict(os.environ, TREE=str(cls.tree), PATCH_ONLY="1", ARCH="arm")
        return run("bash", REPO / "bootstrap/bootstrap.sh", env=env)

    def test_edits_apply_once(self):
        before = run("git", "-C", self.tree, "diff")
        self.patch()
        self.assertEqual(before, run("git", "-C", self.tree, "diff"))
        self.assertIn('TERMUX_APP__PACKAGE_NAME="com.tenrex"', before)

    def deb(self, name, depends="", arch="arm", **fields):
        root = pathlib.Path(tempfile.mkdtemp(dir=self.tmp))
        (root / PREFIX / "share" / name).mkdir(parents=True)
        (root / PREFIX / "share" / name / "file").write_text(name)
        (root / PREFIX / "etc/profile.d").mkdir(parents=True)
        (root / "DEBIAN").mkdir()
        control = {"Package": name, "Version": "1", "Architecture": arch, "Maintainer": "t",
                   "Depends": depends, **fields, "Description": "t"}
        (root / "DEBIAN/control").write_text("".join(f"{k}: {v}\n" for k, v in control.items() if v))
        run("dpkg-deb", "-Zxz", "--root-owner-group", "--build", root, self.out / f"{name}_1_{arch}.deb")

    def build(self, debs):
        self.out = self.tree / "output"
        shutil.rmtree(self.out, ignore_errors=True)
        self.out.mkdir()
        for args in debs:
            self.deb(**args)
        # Stand-ins for the compile itself and for the builder's fixed paths.
        (self.tree / "build-package.sh").write_text("#!/bin/bash\nexit 0\n")
        (self.tree / "build-package.sh").chmod(0o755)
        script = self.tree / "scripts/build-bootstraps.sh"
        for path, old, new in (
            (script, "/home/builder/termux-packages", str(self.tree)),
            (self.tree / "scripts/build/termux_step_handle_buildarch.sh", "/data/TERMUX_ARCH", str(self.tmp / "ARCH")),
        ):
            text = path.read_text()
            self.addCleanup(path.write_text, text)
            path.write_text(text.replace(old, new))
        env = dict(os.environ, TERMUX_TOPDIR=str(self.tmp / "build"))
        done = subprocess.run(["bash", str(script), "--architectures", "arm", "--add", "openssh"], env=env,
                              cwd=self.tree, text=True, stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        return done

    def requested(self):
        """What build-bootstraps.sh asks for, as .debs with no dependencies."""
        text = (self.tree / "scripts/build-bootstraps.sh").read_text()
        names = set(re.findall(r'PACKAGES\+=\("([a-z0-9-]+)"\)', text)) | {"openssh"}
        names.remove("proot")  # only with --android10
        return {n: dict(name=n) for n in names}

    def test_bootstrap(self):
        debs = self.requested()
        debs["openssh"]["depends"] = "krb5, openssl (>= 1:3), libc++ | libcxx"
        debs["libcxx"] = dict(name="libcxx")
        debs["krb5"] = dict(name="krb5", depends="resolv-thing")
        debs["resolv-conf"] = dict(name="resolv-conf", arch="all", Provides="resolv-thing (= 1)")
        debs["openssl"] = dict(name="openssl")
        # Compiled along the way, and not needed at run time.
        debs["dpkg-perl"] = dict(name="dpkg-perl", depends="clang")
        debs["dpkg-scanpackages"] = dict(name="dpkg-scanpackages", depends="dpkg-perl", arch="all")
        debs["openssl-static"] = dict(name="openssl-static")
        done = self.build(debs.values())
        self.assertEqual(done.returncode, 0, done.stdout[-3000:])
        z = zipfile.ZipFile(self.tree / "bootstrap-arm.zip")
        packages = re.findall(r"^Package: (.+)$", z.read("var/lib/dpkg/status").decode(), re.M)
        self.assertEqual(sorted(packages), sorted(set(debs) - {"dpkg-perl", "dpkg-scanpackages", "openssl-static"}))
        self.assertIn("share/krb5/file", z.namelist())
        self.assertNotIn("share/dpkg-perl/file", z.namelist())
        stage = z.read(SECOND_STAGE).decode()
        self.assertIn('export TERMUX_PACKAGE_MANAGER="apt"\n', stage)
        self.assertIn('export TERMUX_PACKAGE_ARCH="arm"\n', stage)
        self.assertNotIn("com.termux/files", stage)

    def test_missing_dependency_stops_the_build(self):
        debs = self.requested()
        debs["openssh"]["depends"] = "krb5"
        done = self.build(debs.values())
        self.assertNotEqual(done.returncode, 0)
        self.assertIn("no .deb for krb5 (needed by openssh)", done.stdout)


if __name__ == "__main__":
    unittest.main()
