"""Verify a trusted build ZIP and its SHA-256 sidecar without extraction."""
import argparse
import hashlib
from pathlib import Path, PureWindowsPath
import re
import stat
import sys
import zipfile
import zlib


def verify_checksum(archive: Path, checksum: Path) -> None:
    """Verify one GNU sha256sum record naming the archive."""
    record = checksum.read_text(encoding="utf-8").splitlines()
    match = re.fullmatch(r"([0-9a-fA-F]{64}) [ *](.+)", record[0]) if len(record) == 1 else None
    if match is None or match.group(2) != archive.name:
        raise ValueError(f"{checksum}: expected one SHA-256 record naming {archive.name}")
    with archive.open("rb") as stream:
        digest = hashlib.file_digest(stream, "sha256").hexdigest()
    if digest != match.group(1).lower():
        raise ValueError(f"{archive}: SHA-256 checksum mismatch")


def verify_members(bundle: zipfile.ZipFile) -> int:
    """Check member names, types and CRCs; do not extract any files."""
    seen = set()
    for entry in bundle.infolist():
        name = entry.orig_filename
        if name in seen:
            raise ValueError(f"Duplicate ZIP member: {name!r}")
        seen.add(name)
        parts = name.removesuffix("/").split("/")
        if ("\\" in name or "\0" in name or PureWindowsPath(name).drive
                or any(part in ("", ".", "..") for part in parts)):
            raise ValueError(f"Unsafe ZIP member name: {name!r}")
        if entry.create_system == 3:
            kind = stat.S_IFMT(entry.external_attr >> 16)
            expected = stat.S_IFDIR if entry.is_dir() else stat.S_IFREG
            if kind not in (0, expected):
                raise ValueError(f"Unsupported ZIP member type: {name!r}")
        if entry.flag_bits & 1:
            raise ValueError(f"Encrypted ZIP member: {name!r}")
    bad = bundle.testzip()
    if bad is not None:
        raise ValueError(f"Invalid CRC for ZIP member: {bad!r}")
    return len(seen)


def verify(archive: Path, checksum: Path) -> int:
    """Validate a trusted release archive, returning its entry count."""
    verify_checksum(archive, checksum)
    with zipfile.ZipFile(archive) as bundle:
        return verify_members(bundle)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description=__doc__,
        epilog="Example: python tools/verify_zip.py dist/app.zip",
    )
    parser.add_argument("archive", type=Path, help="ZIP archive")
    parser.add_argument("--checksum", type=Path, help="SHA-256 sidecar (default: ARCHIVE.sha256)")
    args = parser.parse_args(argv)
    checksum = args.checksum or args.archive.with_name(args.archive.name + ".sha256")
    try:
        count = verify(args.archive, checksum)
    except (OSError, ValueError, RuntimeError, zipfile.BadZipFile, zlib.error) as error:
        print(f"Verification failed: {error}", file=sys.stderr)
        return 1
    print(f"Verified {args.archive.name}: {count} entries, SHA-256 and CRC OK")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
