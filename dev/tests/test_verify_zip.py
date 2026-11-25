import hashlib
from pathlib import Path
import stat
import struct
import subprocess
import sys
import tempfile
import unittest
import warnings
import zipfile

TOOL = Path(__file__).resolve().parents[1] / "tools" / "verify_zip.py"


class VerifyZipTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.archive = self.root / "app release.zip"
        self.checksum = self.archive.with_name(self.archive.name + ".sha256")

    def make_archive(self, entries):
        with zipfile.ZipFile(self.archive, "w", zipfile.ZIP_STORED) as bundle:
            for name, content in entries:
                bundle.writestr(name, content)
        self.write_checksum()

    def write_checksum(self, marker=" "):
        digest = hashlib.sha256(self.archive.read_bytes()).hexdigest()
        self.checksum.write_text(f"{digest} {marker}{self.archive.name}\n", encoding="utf-8")

    def run_tool(self, *args):
        return subprocess.run(
            [sys.executable, str(TOOL), *map(str, args)],
            capture_output=True, text=True, timeout=10,
        )

    def assert_failure(self, result, message):
        self.assertEqual(result.returncode, 1, result.stderr)
        self.assertEqual(result.stdout, "")
        self.assertIn(message, result.stderr)

    def test_valid_archive(self):
        self.make_archive([("public/", b""), ("public/index.html", b"Hello")])
        result = self.run_tool(self.archive)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("2 entries", result.stdout)
        self.assertEqual(result.stderr, "")
        self.assertFalse((self.root / "public").exists())

    def test_binary_checksum_and_explicit_path(self):
        self.make_archive([("VERSION", b"1.0.0")])
        self.write_checksum("*")
        custom = self.root / "custom.sha256"
        self.checksum.rename(custom)
        result = self.run_tool(self.archive, "--checksum", custom)
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_missing_checksum(self):
        self.make_archive([("file", b"data")])
        self.checksum.unlink()
        self.assert_failure(self.run_tool(self.archive), "Verification failed")

    def test_wrong_digest(self):
        self.make_archive([("file", b"data")])
        self.checksum.write_text(f"{'0' * 64}  {self.archive.name}\n", encoding="utf-8")
        self.assert_failure(self.run_tool(self.archive), "checksum mismatch")

    def test_wrong_archive_name(self):
        self.make_archive([("file", b"data")])
        self.checksum.write_text(self.checksum.read_text().replace(self.archive.name, "other.zip"))
        self.assert_failure(self.run_tool(self.archive), "expected one SHA-256 record")

    def test_duplicate_members(self):
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", UserWarning)
            self.make_archive([("file", b"first"), ("file", b"second")])
        self.assert_failure(self.run_tool(self.archive), "Duplicate ZIP member")

    def test_unsafe_names(self):
        for name in ("../file", "a/../file", "/file", "C:/file", "a//file", "./file"):
            with self.subTest(name=name):
                self.make_archive([(name, b"data")])
                self.assert_failure(self.run_tool(self.archive), "Unsafe ZIP member name")

    def test_raw_backslash_member(self):
        # ZipInfo normalizes backslashes when writing on Windows. Construct
        # the raw name in both headers instead of relying on host behavior.
        self.make_archive([("a/file", b"data")])
        data = self.archive.read_bytes()
        self.assertEqual(data.count(b"a/file"), 2)
        self.archive.write_bytes(data.replace(b"a/file", b"a\\file"))
        self.write_checksum()
        self.assert_failure(self.run_tool(self.archive), "Unsafe ZIP member name")

    def test_special_file_types(self):
        for mode in (stat.S_IFLNK, stat.S_IFIFO):
            with self.subTest(mode=mode):
                member = zipfile.ZipInfo("special")
                member.create_system = 3
                member.external_attr = (mode | 0o777) << 16
                self.make_archive([(member, b"target")])
                self.assert_failure(self.run_tool(self.archive), "Unsupported ZIP member type")

    def test_crc_failure_with_matching_checksum(self):
        self.make_archive([("file", b"data")])
        data = bytearray(self.archive.read_bytes())
        name_length, extra_length = struct.unpack_from("<HH", data, 26)
        data[30 + name_length + extra_length] ^= 1
        self.archive.write_bytes(data)
        self.write_checksum()
        self.assert_failure(self.run_tool(self.archive), "Invalid CRC")

    def test_invalid_archive(self):
        self.archive.write_bytes(b"not a ZIP")
        self.write_checksum()
        self.assert_failure(self.run_tool(self.archive), "Verification failed")

    def test_help_and_missing_argument(self):
        self.assertEqual(self.run_tool("--help").returncode, 0)
        self.assertEqual(self.run_tool().returncode, 2)


if __name__ == "__main__":
    unittest.main()
